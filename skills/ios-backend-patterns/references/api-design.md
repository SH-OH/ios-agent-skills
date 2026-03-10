# API Design Patterns

Detailed reference for API structure, data access layers, middleware, authentication, and rate limiting.

## RESTful API Structure

### Resource-Based URL Design

```typescript
// Resource-based URLs with standard HTTP methods
GET    /api/markets                 # List resources
GET    /api/markets/:id             # Get single resource
POST   /api/markets                 # Create resource
PUT    /api/markets/:id             # Replace resource
PATCH  /api/markets/:id             # Update resource
DELETE /api/markets/:id             # Delete resource

// Query parameters for filtering, sorting, pagination
GET /api/markets?status=active&sort=volume&limit=20&offset=0
```

### Nested Resources

```typescript
// Sub-resources scoped to a parent
GET    /api/markets/:marketId/positions          # List positions for a market
POST   /api/markets/:marketId/positions          # Create a position in a market
GET    /api/markets/:marketId/positions/:posId   # Get a specific position
```

### Standard Response Envelope

```typescript
// Success response
{
  "success": true,
  "data": { ... },
  "meta": {
    "total": 100,
    "limit": 20,
    "offset": 0
  }
}

// Error response
{
  "success": false,
  "error": "Resource not found",
  "details": []
}
```

## Repository Pattern

Abstract data access logic behind an interface so that the storage backend can be swapped without changing business logic.

```typescript
interface MarketRepository {
  findAll(filters?: MarketFilters): Promise<Market[]>
  findById(id: string): Promise<Market | null>
  findByIds(ids: string[]): Promise<Market[]>
  create(data: CreateMarketDto): Promise<Market>
  update(id: string, data: UpdateMarketDto): Promise<Market>
  delete(id: string): Promise<void>
}

class SupabaseMarketRepository implements MarketRepository {
  async findAll(filters?: MarketFilters): Promise<Market[]> {
    let query = supabase.from('markets').select('*')

    if (filters?.status) {
      query = query.eq('status', filters.status)
    }

    if (filters?.limit) {
      query = query.limit(filters.limit)
    }

    const { data, error } = await query

    if (error) throw new Error(error.message)
    return data
  }

  async findById(id: string): Promise<Market | null> {
    const { data, error } = await supabase
      .from('markets')
      .select('*')
      .eq('id', id)
      .single()

    if (error) {
      if (error.code === 'PGRST116') return null // Not found
      throw new Error(error.message)
    }
    return data
  }

  async findByIds(ids: string[]): Promise<Market[]> {
    const { data, error } = await supabase
      .from('markets')
      .select('*')
      .in('id', ids)

    if (error) throw new Error(error.message)
    return data ?? []
  }

  async create(data: CreateMarketDto): Promise<Market> {
    const { data: market, error } = await supabase
      .from('markets')
      .insert(data)
      .select()
      .single()

    if (error) throw new Error(error.message)
    return market
  }

  async update(id: string, data: UpdateMarketDto): Promise<Market> {
    const { data: market, error } = await supabase
      .from('markets')
      .update(data)
      .eq('id', id)
      .select()
      .single()

    if (error) throw new Error(error.message)
    return market
  }

  async delete(id: string): Promise<void> {
    const { error } = await supabase
      .from('markets')
      .delete()
      .eq('id', id)

    if (error) throw new Error(error.message)
  }
}
```

## Service Layer Pattern

Separate business logic from data access. Services orchestrate repositories, apply validation, and implement domain rules.

```typescript
class MarketService {
  constructor(private marketRepo: MarketRepository) {}

  async searchMarkets(query: string, limit: number = 10): Promise<Market[]> {
    // Business logic
    const embedding = await generateEmbedding(query)
    const results = await this.vectorSearch(embedding, limit)

    // Fetch full data
    const markets = await this.marketRepo.findByIds(results.map(r => r.id))

    // Sort by similarity
    return markets.sort((a, b) => {
      const scoreA = results.find(r => r.id === a.id)?.score || 0
      const scoreB = results.find(r => r.id === b.id)?.score || 0
      return scoreA - scoreB
    })
  }

  async createMarket(data: CreateMarketDto, userId: string): Promise<Market> {
    // Validate business rules
    if (data.endDate && new Date(data.endDate) < new Date()) {
      throw new ApiError(400, 'End date must be in the future')
    }

    // Enrich data
    const marketData = {
      ...data,
      creatorId: userId,
      status: 'pending',
      createdAt: new Date().toISOString()
    }

    return this.marketRepo.create(marketData)
  }

  async closeMarket(id: string, userId: string): Promise<Market> {
    const market = await this.marketRepo.findById(id)

    if (!market) throw new ApiError(404, 'Market not found')
    if (market.creatorId !== userId) throw new ApiError(403, 'Not authorized')
    if (market.status === 'closed') throw new ApiError(400, 'Already closed')

    return this.marketRepo.update(id, { status: 'closed' })
  }

  private async vectorSearch(embedding: number[], limit: number) {
    // Vector search implementation
  }
}
```

## Middleware Pattern

Build a composable request/response processing pipeline. Each middleware can inspect, modify, or short-circuit the request.

### Authentication Middleware

```typescript
export function withAuth(handler: NextApiHandler): NextApiHandler {
  return async (req, res) => {
    const token = req.headers.authorization?.replace('Bearer ', '')

    if (!token) {
      return res.status(401).json({ error: 'Unauthorized' })
    }

    try {
      const user = await verifyToken(token)
      req.user = user
      return handler(req, res)
    } catch (error) {
      return res.status(401).json({ error: 'Invalid token' })
    }
  }
}

// Usage
export default withAuth(async (req, res) => {
  // Handler has access to req.user
})
```

### Validation Middleware

```typescript
import { z } from 'zod'

export function withValidation<T>(
  schema: z.Schema<T>,
  handler: (req: Request, validated: T) => Promise<Response>
) {
  return async (req: Request): Promise<Response> => {
    try {
      const body = await req.json()
      const validated = schema.parse(body)
      return handler(req, validated)
    } catch (error) {
      if (error instanceof z.ZodError) {
        return NextResponse.json({
          success: false,
          error: 'Validation failed',
          details: error.errors
        }, { status: 400 })
      }
      throw error
    }
  }
}

// Usage
const CreateMarketSchema = z.object({
  title: z.string().min(1).max(200),
  description: z.string().optional(),
  endDate: z.string().datetime().optional()
})

export const POST = withValidation(CreateMarketSchema, async (req, data) => {
  const market = await marketService.createMarket(data)
  return NextResponse.json({ success: true, data: market }, { status: 201 })
})
```

### Composing Multiple Middleware

```typescript
// Compose middleware functions
function compose(...middlewares: Function[]) {
  return (handler: NextApiHandler) =>
    middlewares.reduceRight((acc, mw) => mw(acc), handler)
}

// Usage
export default compose(
  withAuth,
  withRateLimit(100, 60000),
  withLogging
)(async (req, res) => {
  // Fully protected, rate-limited, logged handler
})
```

## Authentication & Authorization

### JWT Token Validation

```typescript
import jwt from 'jsonwebtoken'

interface JWTPayload {
  userId: string
  email: string
  role: 'admin' | 'user'
}

export function verifyToken(token: string): JWTPayload {
  try {
    const payload = jwt.verify(token, process.env.JWT_SECRET!) as JWTPayload
    return payload
  } catch (error) {
    throw new ApiError(401, 'Invalid token')
  }
}

export async function requireAuth(request: Request) {
  const token = request.headers.get('authorization')?.replace('Bearer ', '')

  if (!token) {
    throw new ApiError(401, 'Missing authorization token')
  }

  return verifyToken(token)
}

// Usage in API route
export async function GET(request: Request) {
  const user = await requireAuth(request)

  const data = await getDataForUser(user.userId)

  return NextResponse.json({ success: true, data })
}
```

### Token Refresh Flow

```typescript
export function generateTokenPair(user: User) {
  const accessToken = jwt.sign(
    { userId: user.id, email: user.email, role: user.role },
    process.env.JWT_SECRET!,
    { expiresIn: '15m' }
  )

  const refreshToken = jwt.sign(
    { userId: user.id, type: 'refresh' },
    process.env.REFRESH_SECRET!,
    { expiresIn: '7d' }
  )

  return { accessToken, refreshToken }
}

export async function POST(request: Request) {
  const { refreshToken } = await request.json()

  try {
    const payload = jwt.verify(
      refreshToken,
      process.env.REFRESH_SECRET!
    ) as { userId: string }

    const user = await getUserById(payload.userId)
    if (!user) throw new ApiError(401, 'User not found')

    const tokens = generateTokenPair(user)
    return NextResponse.json({ success: true, ...tokens })
  } catch {
    return NextResponse.json(
      { success: false, error: 'Invalid refresh token' },
      { status: 401 }
    )
  }
}
```

### Role-Based Access Control

```typescript
type Permission = 'read' | 'write' | 'delete' | 'admin'

interface User {
  id: string
  role: 'admin' | 'moderator' | 'user'
}

const rolePermissions: Record<User['role'], Permission[]> = {
  admin: ['read', 'write', 'delete', 'admin'],
  moderator: ['read', 'write', 'delete'],
  user: ['read', 'write']
}

export function hasPermission(user: User, permission: Permission): boolean {
  return rolePermissions[user.role].includes(permission)
}

export function requirePermission(permission: Permission) {
  return async (request: Request) => {
    const user = await requireAuth(request)

    if (!hasPermission(user, permission)) {
      throw new ApiError(403, 'Insufficient permissions')
    }

    return user
  }
}

// Usage
export const DELETE = requirePermission('delete')(async (request: Request) => {
  // Handler with permission check
})
```

## Rate Limiting

### In-Memory Rate Limiter

```typescript
class RateLimiter {
  private requests = new Map<string, number[]>()

  async checkLimit(
    identifier: string,
    maxRequests: number,
    windowMs: number
  ): Promise<boolean> {
    const now = Date.now()
    const requests = this.requests.get(identifier) || []

    // Remove old requests outside window
    const recentRequests = requests.filter(time => now - time < windowMs)

    if (recentRequests.length >= maxRequests) {
      return false  // Rate limit exceeded
    }

    // Add current request
    recentRequests.push(now)
    this.requests.set(identifier, recentRequests)

    return true
  }
}

const limiter = new RateLimiter()

export async function GET(request: Request) {
  const ip = request.headers.get('x-forwarded-for') || 'unknown'

  const allowed = await limiter.checkLimit(ip, 100, 60000)  // 100 req/min

  if (!allowed) {
    return NextResponse.json({
      error: 'Rate limit exceeded'
    }, { status: 429 })
  }

  // Continue with request
}
```

### Rate Limiter as Middleware

```typescript
export function withRateLimit(
  maxRequests: number,
  windowMs: number
) {
  const limiter = new RateLimiter()

  return (handler: NextApiHandler): NextApiHandler => {
    return async (req, res) => {
      const identifier = req.headers['x-forwarded-for'] as string || 'unknown'

      const allowed = await limiter.checkLimit(identifier, maxRequests, windowMs)

      if (!allowed) {
        return res.status(429).json({ error: 'Rate limit exceeded' })
      }

      return handler(req, res)
    }
  }
}

// Usage: 10 requests per minute on login endpoint
export default withRateLimit(10, 60000)(async (req, res) => {
  // Login handler
})
```
