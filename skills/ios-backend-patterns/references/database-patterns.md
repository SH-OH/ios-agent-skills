# Database & Infrastructure Patterns

Detailed reference for query optimization, caching, error handling, background jobs, and logging.

## Query Optimization

### Select Only Needed Columns

```typescript
// GOOD: Select only needed columns
const { data } = await supabase
  .from('markets')
  .select('id, name, status, volume')
  .eq('status', 'active')
  .order('volume', { ascending: false })
  .limit(10)

// BAD: Select everything
const { data } = await supabase
  .from('markets')
  .select('*')
```

### Index-Aware Queries

```typescript
// GOOD: Query on indexed columns
const { data } = await supabase
  .from('markets')
  .select('id, name, status')
  .eq('status', 'active')        // Indexed column
  .gte('created_at', startDate)   // Indexed column
  .order('created_at', { ascending: false })
  .limit(20)

// BAD: Query on unindexed computed values
const { data } = await supabase
  .from('markets')
  .select('*')
  .filter('lower(name)', 'like', `%${query}%`)  // Full table scan
```

### Pagination with Cursors

```typescript
// Cursor-based pagination (efficient for large datasets)
async function getMarketsCursor(cursor?: string, limit = 20) {
  let query = supabase
    .from('markets')
    .select('id, name, created_at')
    .order('created_at', { ascending: false })
    .limit(limit + 1)  // Fetch one extra to check if there are more

  if (cursor) {
    query = query.lt('created_at', cursor)
  }

  const { data, error } = await query
  if (error) throw new Error(error.message)

  const hasMore = data.length > limit
  const items = hasMore ? data.slice(0, limit) : data
  const nextCursor = hasMore ? items[items.length - 1].created_at : null

  return { items, nextCursor, hasMore }
}
```

## N+1 Query Prevention

### The Problem

```typescript
// BAD: N+1 query problem
const markets = await getMarkets()
for (const market of markets) {
  market.creator = await getUser(market.creator_id)  // N queries
}
```

### The Solution: Batch Fetching

```typescript
// GOOD: Batch fetch with a single query
const markets = await getMarkets()
const creatorIds = markets.map(m => m.creator_id)
const creators = await getUsers(creatorIds)  // 1 query
const creatorMap = new Map(creators.map(c => [c.id, c]))

markets.forEach(market => {
  market.creator = creatorMap.get(market.creator_id)
})
```

### Using Supabase Joins

```typescript
// GOOD: Let Supabase handle the join
const { data } = await supabase
  .from('markets')
  .select(`
    id,
    name,
    status,
    creator:profiles!creator_id (
      id,
      username,
      avatar_url
    )
  `)
  .eq('status', 'active')
  .limit(20)
```

### DataLoader Pattern

```typescript
// Generic batching utility
class DataLoader<K, V> {
  private batch: K[] = []
  private scheduled = false
  private cache = new Map<K, Promise<V | undefined>>()

  constructor(private batchFn: (keys: K[]) => Promise<Map<K, V>>) {}

  async load(key: K): Promise<V | undefined> {
    if (this.cache.has(key)) return this.cache.get(key)!

    const promise = new Promise<V | undefined>((resolve) => {
      this.batch.push(key)

      if (!this.scheduled) {
        this.scheduled = true
        queueMicrotask(async () => {
          const keys = [...this.batch]
          this.batch = []
          this.scheduled = false

          const results = await this.batchFn(keys)
          keys.forEach(k => {
            const cached = this.cache.get(k)
            if (cached) cached.then(() => resolve(results.get(k)))
          })
        })
      }
    })

    this.cache.set(key, promise)
    return promise
  }
}

// Usage
const userLoader = new DataLoader(async (ids: string[]) => {
  const users = await getUsers(ids)
  return new Map(users.map(u => [u.id, u]))
})
```

## Transaction Pattern

### Supabase RPC Transaction

```typescript
async function createMarketWithPosition(
  marketData: CreateMarketDto,
  positionData: CreatePositionDto
) {
  // Use Supabase transaction via RPC
  const { data, error } = await supabase.rpc('create_market_with_position', {
    market_data: marketData,
    position_data: positionData
  })

  if (error) throw new Error('Transaction failed')
  return data
}
```

### SQL Function for Atomic Operations

```sql
CREATE OR REPLACE FUNCTION create_market_with_position(
  market_data jsonb,
  position_data jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
AS $$
BEGIN
  -- Start transaction automatically
  INSERT INTO markets VALUES (market_data);
  INSERT INTO positions VALUES (position_data);
  RETURN jsonb_build_object('success', true);
EXCEPTION
  WHEN OTHERS THEN
    -- Rollback happens automatically
    RETURN jsonb_build_object('success', false, 'error', SQLERRM);
END;
$$;
```

### Prisma Transaction

```typescript
async function transferFunds(fromId: string, toId: string, amount: number) {
  return prisma.$transaction(async (tx) => {
    const sender = await tx.wallet.findUnique({ where: { id: fromId } })
    if (!sender || sender.balance < amount) {
      throw new Error('Insufficient funds')
    }

    await tx.wallet.update({
      where: { id: fromId },
      data: { balance: { decrement: amount } }
    })

    await tx.wallet.update({
      where: { id: toId },
      data: { balance: { increment: amount } }
    })

    return tx.transaction.create({
      data: { fromId, toId, amount, status: 'completed' }
    })
  })
}
```

## Caching Strategies

### Redis Caching Layer

```typescript
class CachedMarketRepository implements MarketRepository {
  constructor(
    private baseRepo: MarketRepository,
    private redis: RedisClient
  ) {}

  async findById(id: string): Promise<Market | null> {
    // Check cache first
    const cached = await this.redis.get(`market:${id}`)

    if (cached) {
      return JSON.parse(cached)
    }

    // Cache miss - fetch from database
    const market = await this.baseRepo.findById(id)

    if (market) {
      // Cache for 5 minutes
      await this.redis.setex(`market:${id}`, 300, JSON.stringify(market))
    }

    return market
  }

  async update(id: string, data: UpdateMarketDto): Promise<Market> {
    const market = await this.baseRepo.update(id, data)

    // Invalidate cache on write
    await this.invalidateCache(id)

    return market
  }

  async invalidateCache(id: string): Promise<void> {
    await this.redis.del(`market:${id}`)
  }
}
```

### Cache-Aside Pattern

```typescript
async function getMarketWithCache(id: string): Promise<Market> {
  const cacheKey = `market:${id}`

  // Try cache
  const cached = await redis.get(cacheKey)
  if (cached) return JSON.parse(cached)

  // Cache miss - fetch from DB
  const market = await db.markets.findUnique({ where: { id } })

  if (!market) throw new Error('Market not found')

  // Update cache
  await redis.setex(cacheKey, 300, JSON.stringify(market))

  return market
}
```

### Cache Invalidation Strategies

```typescript
// 1. Time-based expiry (TTL)
await redis.setex(key, 300, value)  // Expires in 5 minutes

// 2. Write-through: update cache on every write
async function updateMarket(id: string, data: UpdateMarketDto) {
  const market = await db.markets.update({ where: { id }, data })
  await redis.setex(`market:${id}`, 300, JSON.stringify(market))
  return market
}

// 3. Event-driven invalidation
async function onMarketUpdated(marketId: string) {
  await redis.del(`market:${marketId}`)
  await redis.del('markets:list:active')  // Invalidate list caches too
}

// 4. Cache stampede prevention with locking
async function getWithLock(key: string, fetchFn: () => Promise<unknown>) {
  const cached = await redis.get(key)
  if (cached) return JSON.parse(cached)

  const lockKey = `lock:${key}`
  const acquired = await redis.set(lockKey, '1', 'NX', 'EX', 10)

  if (!acquired) {
    // Another process is fetching; wait and retry
    await new Promise(r => setTimeout(r, 100))
    return getWithLock(key, fetchFn)
  }

  try {
    const data = await fetchFn()
    await redis.setex(key, 300, JSON.stringify(data))
    return data
  } finally {
    await redis.del(lockKey)
  }
}
```

## Error Handling

### Centralized Error Handler

```typescript
class ApiError extends Error {
  constructor(
    public statusCode: number,
    public message: string,
    public isOperational = true
  ) {
    super(message)
    Object.setPrototypeOf(this, ApiError.prototype)
  }
}

// Common error factory methods
class NotFoundError extends ApiError {
  constructor(resource: string) {
    super(404, `${resource} not found`)
  }
}

class ValidationError extends ApiError {
  constructor(message: string) {
    super(400, message)
  }
}

class UnauthorizedError extends ApiError {
  constructor(message = 'Unauthorized') {
    super(401, message)
  }
}

export function errorHandler(error: unknown, req: Request): Response {
  if (error instanceof ApiError) {
    return NextResponse.json({
      success: false,
      error: error.message
    }, { status: error.statusCode })
  }

  if (error instanceof z.ZodError) {
    return NextResponse.json({
      success: false,
      error: 'Validation failed',
      details: error.errors
    }, { status: 400 })
  }

  // Log unexpected errors
  console.error('Unexpected error:', error)

  return NextResponse.json({
    success: false,
    error: 'Internal server error'
  }, { status: 500 })
}

// Usage
export async function GET(request: Request) {
  try {
    const data = await fetchData()
    return NextResponse.json({ success: true, data })
  } catch (error) {
    return errorHandler(error, request)
  }
}
```

### Retry with Exponential Backoff

```typescript
async function fetchWithRetry<T>(
  fn: () => Promise<T>,
  maxRetries = 3
): Promise<T> {
  let lastError: Error

  for (let i = 0; i < maxRetries; i++) {
    try {
      return await fn()
    } catch (error) {
      lastError = error as Error

      if (i < maxRetries - 1) {
        // Exponential backoff: 1s, 2s, 4s
        const delay = Math.pow(2, i) * 1000
        await new Promise(resolve => setTimeout(resolve, delay))
      }
    }
  }

  throw lastError!
}

// Usage
const data = await fetchWithRetry(() => fetchFromAPI())
```

### Retry with Jitter

```typescript
async function fetchWithRetryAndJitter<T>(
  fn: () => Promise<T>,
  options: {
    maxRetries?: number
    baseDelay?: number
    maxDelay?: number
    retryableErrors?: string[]
  } = {}
): Promise<T> {
  const {
    maxRetries = 3,
    baseDelay = 1000,
    maxDelay = 30000,
    retryableErrors = []
  } = options

  let lastError: Error

  for (let i = 0; i < maxRetries; i++) {
    try {
      return await fn()
    } catch (error) {
      lastError = error as Error

      // Check if error is retryable
      if (retryableErrors.length > 0) {
        const isRetryable = retryableErrors.some(e =>
          lastError.message.includes(e)
        )
        if (!isRetryable) throw lastError
      }

      if (i < maxRetries - 1) {
        // Exponential backoff with jitter
        const exponentialDelay = Math.min(
          baseDelay * Math.pow(2, i),
          maxDelay
        )
        const jitter = Math.random() * exponentialDelay * 0.1
        const delay = exponentialDelay + jitter

        await new Promise(resolve => setTimeout(resolve, delay))
      }
    }
  }

  throw lastError!
}
```

## Background Jobs & Queues

### Simple Queue Pattern

```typescript
class JobQueue<T> {
  private queue: T[] = []
  private processing = false

  async add(job: T): Promise<void> {
    this.queue.push(job)

    if (!this.processing) {
      this.process()
    }
  }

  private async process(): Promise<void> {
    this.processing = true

    while (this.queue.length > 0) {
      const job = this.queue.shift()!

      try {
        await this.execute(job)
      } catch (error) {
        console.error('Job failed:', error)
      }
    }

    this.processing = false
  }

  private async execute(job: T): Promise<void> {
    // Override in subclass or pass as constructor argument
  }
}

// Usage for indexing markets
interface IndexJob {
  marketId: string
}

const indexQueue = new JobQueue<IndexJob>()

export async function POST(request: Request) {
  const { marketId } = await request.json()

  // Add to queue instead of blocking
  await indexQueue.add({ marketId })

  return NextResponse.json({ success: true, message: 'Job queued' })
}
```

### Priority Queue

```typescript
interface PriorityJob<T> {
  data: T
  priority: number  // Lower number = higher priority
  createdAt: number
}

class PriorityJobQueue<T> {
  private queue: PriorityJob<T>[] = []
  private processing = false

  async add(data: T, priority = 5): Promise<void> {
    this.queue.push({
      data,
      priority,
      createdAt: Date.now()
    })

    // Sort by priority, then by creation time
    this.queue.sort((a, b) =>
      a.priority !== b.priority
        ? a.priority - b.priority
        : a.createdAt - b.createdAt
    )

    if (!this.processing) {
      this.process()
    }
  }

  private async process(): Promise<void> {
    this.processing = true

    while (this.queue.length > 0) {
      const job = this.queue.shift()!

      try {
        await this.execute(job.data)
      } catch (error) {
        console.error('Job failed:', error)
      }
    }

    this.processing = false
  }

  private async execute(data: T): Promise<void> {
    // Job execution logic
  }
}
```

### Dead Letter Queue

```typescript
interface FailedJob<T> {
  data: T
  error: string
  attempts: number
  lastAttempt: string
}

class ResilientJobQueue<T> {
  private queue: T[] = []
  private deadLetterQueue: FailedJob<T>[] = []
  private processing = false
  private maxRetries: number

  constructor(
    private executeFn: (job: T) => Promise<void>,
    maxRetries = 3
  ) {
    this.maxRetries = maxRetries
  }

  async add(job: T): Promise<void> {
    this.queue.push(job)
    if (!this.processing) this.process()
  }

  private async process(): Promise<void> {
    this.processing = true

    while (this.queue.length > 0) {
      const job = this.queue.shift()!
      let attempts = 0

      while (attempts < this.maxRetries) {
        try {
          await this.executeFn(job)
          break
        } catch (error) {
          attempts++
          if (attempts >= this.maxRetries) {
            this.deadLetterQueue.push({
              data: job,
              error: (error as Error).message,
              attempts,
              lastAttempt: new Date().toISOString()
            })
          } else {
            await new Promise(r =>
              setTimeout(r, Math.pow(2, attempts) * 1000)
            )
          }
        }
      }
    }

    this.processing = false
  }

  getDeadLetters(): FailedJob<T>[] {
    return [...this.deadLetterQueue]
  }
}
```

## Structured Logging

### Logger Implementation

```typescript
interface LogContext {
  userId?: string
  requestId?: string
  method?: string
  path?: string
  [key: string]: unknown
}

class Logger {
  log(level: 'info' | 'warn' | 'error', message: string, context?: LogContext) {
    const entry = {
      timestamp: new Date().toISOString(),
      level,
      message,
      ...context
    }

    console.log(JSON.stringify(entry))
  }

  info(message: string, context?: LogContext) {
    this.log('info', message, context)
  }

  warn(message: string, context?: LogContext) {
    this.log('warn', message, context)
  }

  error(message: string, error: Error, context?: LogContext) {
    this.log('error', message, {
      ...context,
      error: error.message,
      stack: error.stack
    })
  }
}

const logger = new Logger()
```

### Request Logging Middleware

```typescript
export function withLogging(handler: NextApiHandler): NextApiHandler {
  return async (req, res) => {
    const requestId = crypto.randomUUID()
    const start = Date.now()

    logger.info('Request started', {
      requestId,
      method: req.method,
      path: req.url
    })

    try {
      const result = await handler(req, res)

      logger.info('Request completed', {
        requestId,
        method: req.method,
        path: req.url,
        status: res.statusCode,
        duration: Date.now() - start
      })

      return result
    } catch (error) {
      logger.error('Request failed', error as Error, {
        requestId,
        method: req.method,
        path: req.url,
        duration: Date.now() - start
      })
      throw error
    }
  }
}
```

### Usage in API Routes

```typescript
export async function GET(request: Request) {
  const requestId = crypto.randomUUID()

  logger.info('Fetching markets', {
    requestId,
    method: 'GET',
    path: '/api/markets'
  })

  try {
    const markets = await fetchMarkets()
    return NextResponse.json({ success: true, data: markets })
  } catch (error) {
    logger.error('Failed to fetch markets', error as Error, { requestId })
    return NextResponse.json({ error: 'Internal error' }, { status: 500 })
  }
}
```

---

> Choose patterns that match your application's complexity. Start simple and add layers (caching, queues, retries) as traffic and reliability requirements grow.
