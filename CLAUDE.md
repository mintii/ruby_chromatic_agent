# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is the **Chromatic Agent** — a conversational Ruby CLI that helps users explore color palettes, art techniques, artists, and art history. It is a Ruby port of a Python agent using the Anthropic Ruby SDK.

The project is currently in the planning/build phase. The implementation plan lives in [plan.md](plan.md).

## Setup

```bash
bundle install
```

Create a `.env` file with:
```
ANTHROPIC_API_KEY=...
TAVILY_API_KEY=...
```

## Running

```bash
ruby main.rb
```

There is no test suite yet. Verify tools offline in IRB before wiring network-dependent tools:

```bash
irb -r ./tools/palette_tool
irb -r ./tools/technique_tool
```

## Architecture

### Conversation Loop (Two Levels)

- **Outer loop** (`agent.rb`): managed manually — one iteration per user message, appending to `@messages`
- **Inner loop** (SDK `tool_runner`): handles tool_use → tool_result cycles within a single turn automatically

```
main.rb  →  ChromaticAgent#chat  →  @client.beta.messages.tool_runner
                                          ↕  tool calls (tool_use blocks)
                                       TOOLS array (5 BaseTool subclasses)
```

### Key Files

| File | Purpose |
|------|---------|
| `main.rb` | Terminal REPL — banner, input loop, `exit`/`quit`/`summary` commands |
| `agent.rb` | `ChromaticAgent` class, `TOOLS` constant, `CHROMATIC_SYSTEM_PROMPT` |
| `memory.rb` | `SessionMemory` singleton (`SESSION = SessionMemory.new`) tracking palettes, techniques, artists, styles |
| `tools/palette_tool.rb` | Keyword-scored JSON lookup against `data/palettes.json` |
| `tools/technique_tool.rb` | Same pattern as palette, with medium filter (`watercolor`/`gouache`/`both`) |
| `tools/art_lookup_tool.rb` | Faraday calls to Art Institute of Chicago + Met Museum APIs (no auth) |
| `tools/artist_discovery_tool.rb` | `mediawiki_api` gem; filters disambiguation/list pages; detects living artists via `Category:Living_people` |
| `tools/web_search_tool.rb` | Tavily API via Faraday at `https://api.tavily.com/search` |

### Tool Pattern

Every tool subclasses `Anthropic::BaseTool`, declares input schema via `Anthropic::BaseModel`, and implements `call(input)`:

```ruby
class PaletteTool < Anthropic::BaseTool
  @@data ||= JSON.parse(File.read("data/palettes.json"))

  def call(input)
    # ... keyword scoring ...
    SESSION.add_palette(result)
    result
  end
end
```

### Recommended Build Order

1. `Gemfile` + `.env`
2. Copy `data/` directory
3. `memory.rb`
4. `palette_tool.rb` and `technique_tool.rb` (self-contained, verify offline first)
5. `agent.rb` with just those two tools — confirm `tool_runner` loop works in IRB
6. Port remaining network tools (`art_lookup_tool.rb`, `artist_discovery_tool.rb`, `web_search_tool.rb`)
7. `main.rb` last
