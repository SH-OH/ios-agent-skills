# iOS Agent Skills

Expert iOS/Swift development skills for AI coding agents, built on the [Agent Skills](https://github.com/vercel-labs/agent-skills) format.

## Available Skills

| Skill | Description |
|-------|-------------|
| swift-coding-standards | Universal Swift coding standards following Apple's API Design Guidelines |
| swiftui-patterns | SwiftUI view composition, state management, and performance patterns |
| ios-architecture | MVVM, TCA, Clean Architecture, and project structure |
| ios-code-review | Code review checklists for quality, security, and concurrency |
| ios-security-review | OWASP Mobile Top 10, Keychain, ATS, and security review workflows |
| swift-tdd-workflow | Test-Driven Development with Swift Testing and XCUITest |
| xcode-build-resolver | Swift compilation and Xcode build error resolution |
| ios-backend-patterns | Backend API design, database, and caching patterns |
| liquid-glass | iOS 26 Liquid Glass design system guide |
| foundation-models | iOS 26 FoundationModels on-device LLM framework |

## Installation

```bash
# Install all skills
npx skills add SH-OH/ios-agent-skills -y

# Install a specific skill
npx skills add SH-OH/ios-agent-skills --skill swift-coding-standards
```

## Usage

Skills activate automatically for relevant tasks. Examples:
- "Review this Swift code for security issues"
- "Set up TCA architecture for this feature"
- "Fix this Xcode build error"
- "Add Liquid Glass effect to this view"

## License

MIT

## Acknowledgments

This project is forked from [everything-claude-code-ios](https://github.com/OkminLee/everything-claude-code-ios) by [@OkminLee](https://github.com/OkminLee).
Special thanks to OkminLee for creating the original comprehensive iOS development plugin for Claude Code, which served as the foundation for this project.
