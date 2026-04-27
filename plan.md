# Chromatic Agent → Ruby: Conversion Plan

## Mental Model

The OmbuLabs article shows the exact loop you already have in Python — `@messages` array grows each turn, Claude returns `tool_use` blocks, you execute the tool, append a `tool_result`, and loop until Claude returns only text. The Ruby SDK's `BaseTool` class handles tool definition cleanly. The outer multi-turn loop (one per user message) you manage yourself; the inner tool loop (tool_use → tool_result within one turn) the SDK's `tool_runner` handles.

---

## File Structure

```
chromatic_agent_ruby/
├── Gemfile
├── .env
├── main.rb               # terminal loop (mirrors main.py)
├── agent.rb              # ChromaticAgent class + ReAct loop
├── memory.rb             # SessionMemory (direct port)
├── data/
│   ├── palettes.json     # copy as-is
│   └── techniques.json   # copy as-is
└── tools/
    ├── art_lookup_tool.rb
    ├── artist_discovery_tool.rb
    ├── web_search_tool.rb
    ├── palette_tool.rb
    └── technique_tool.rb
```

---

## Phase 1 — Gemfile

```ruby
gem "anthropic"        # Anthropic Ruby SDK
gem "faraday"          # HTTP client (replaces requests)
gem "faraday-retry"    # auto-retry on network errors
gem "mediawiki_api"    # Wikipedia API (replaces wikipedia-api)
gem "dotenv"           # .env loading
```

Add `TAVILY_API_KEY` to `.env` alongside `ANTHROPIC_API_KEY`. No additional gem needed for Tavily — Faraday handles it directly, the same way the OmbuLabs article does.

---

## Phase 2 — Session Memory (`memory.rb`)

Direct port of `memory.py`. Same `SessionMemory` class with `add_artist`, `add_palette`, `add_technique`, `add_style`, `summary`, and `is_empty?`. Use a module-level constant as the singleton:

```ruby
SESSION = SessionMemory.new
```

---

## Phase 3 — Tool Definitions (`tools/`)

Each tool subclasses `Anthropic::BaseTool` from the SDK. The `input_schema` is declared using `Anthropic::BaseModel` and the `call` method receives a typed input object.

**`ArtLookupTool`** — port of `tools/art_lookup.py`
- Uses Faraday to call AIC and Met Museum APIs (same endpoints, no auth needed)
- Returns same formatted string of titles, dates, mediums, image URLs

**`ArtistDiscoveryTool`** — port of `tools/artist_discovery.py`
- Uses `mediawiki_api` gem (same Wikipedia API under the hood)
- Same filtering logic: detect "living" via `Category:Living_people`, skip disambiguation/list pages
- Heuristics (checking lead text for "painter", "watercolorist") port directly

**`WebSearchTool`** — replaces `tools/web_search.py`
- Calls Tavily API via Faraday at `https://api.tavily.com/search`
- Same return shape: title, URL, snippet per result
- Same "verify social handles in-app" disclaimer in output

**`PaletteTool`** — port of `tools/palette.py`
- Load `data/palettes.json` once using `@@data ||= JSON.parse(...)` (Ruby's equivalent of `@lru_cache`)
- Same keyword scoring algorithm (tokenize query, count matches against palette keywords)
- Calls `SESSION.add_palette` after each lookup

**`TechniqueTool`** — port of `tools/technique.py`
- Same pattern as `PaletteTool` but for `data/techniques.json`
- Same medium filter ("watercolor" / "gouache" / "both")
- Calls `SESSION.add_technique` after each lookup

---

## Phase 4 — Agent Loop (`agent.rb`)

Following the OmbuLabs pattern with the SDK's `tool_runner` for the inner loop:

```ruby
TOOLS = [
  ArtLookupTool.new,
  ArtistDiscoveryTool.new,
  WebSearchTool.new,
  PaletteTool.new,
  TechniqueTool.new
]

class ChromaticAgent
  def initialize
    @client = Anthropic::Client.new
    @messages = []
  end

  def chat(user_input)
    @messages << { role: "user", content: user_input }

    runner = @client.beta.messages.tool_runner(
      model: "claude-sonnet-4-6",
      max_tokens: 8000,
      system: CHROMATIC_SYSTEM_PROMPT,
      messages: @messages,
      tools: TOOLS
    )

    final_message = nil
    runner.each_message { |msg| final_message = msg }

    @messages << { role: "assistant", content: final_message.content }

    extract_reply_text(final_message)
  end
end
```

`extract_reply_text` mirrors Python's `get_reply_text`: find the last content block where `type == :text` and return its text. `CHROMATIC_SYSTEM_PROMPT` is a direct copy of the Python constant — no changes needed.

---

## Phase 5 — Entry Point (`main.rb`)

Direct port of `main.py`. Same logic:
- Print banner on start
- `loop` with `print "You: "` and `gets.chomp`
- Handle `exit`/`quit`/`summary` before calling agent
- Call `agent.chat(input)` and print result
- On exit, call `SESSION.summary` and print

---

## Conversion Order

1. Gemfile + `.env` setup
2. Copy `data/` directory
3. Port `memory.rb`
4. Port each tool — start with `palette_tool.rb` (self-contained, no network calls, easy to verify)
5. Build `agent.rb` with just one tool wired up, test in IRB
6. Wire remaining 4 tools
7. Port `main.rb` last

The palette and technique tools can be verified offline. Wire those first to confirm the `BaseTool` + `tool_runner` loop is working before adding the network-dependent tools.

---

## Phase 6 — Gap Fixes (Post-Build Review Against Python Spec)

After completing the initial Ruby port, a review against the original Python spec identified four gaps. These are tracked here in priority order.

### Gap 1 — Palette data missing paint material names ✅ CLOSED
`data/palettes.json` has been rebuilt with full pigment-level detail per color: `name` (artist-grade paint name), `brand_suggestion`, `note` (application guidance), `generic_name` (pigment code, e.g. PB29), `common_name`, `color_description`, `opacity`, and `light_fastness`. Each palette also has an `id` field. The original hex-only format is replaced.

### Gap 2 — `palette_tool.rb` must be updated for the new JSON shape ✅ CLOSED
`format_palette` added as a private method. Each color now renders as name (brand), application note, opacity, and lightfastness. Palette results are separated by `---` dividers for readability.

### Gap 3 — `technique_tool.rb` not using enriched data ✅ CLOSED
`format_technique` added as a private method. Output now includes description, numbered steps, a Tip line, and a Sources line drawn from book/author references in the JSON. Results separated by `---` dividers.

### Gap 4 — System prompt: proactive multi-tool chaining ✅ CLOSED
`CHROMATIC_SYSTEM_PROMPT` in `agent.rb` rewritten with three explicit chaining rules:
1. **Discovery queries** → fire all 5 tools unprompted in order (art lookup → web search → artist discovery → palette → technique)
2. **Living artist** → always follow `artist_discovery_tool` with `web_search_tool` for social/web presence
3. **Style query without names** → use `web_search_tool` first to discover real artist names, then `artist_discovery_tool` for bios

### Gap 5 — Artist discovery is lookup-by-name, not discovery-by-style ✅ CLOSED
Resolved via the Gap 4 system prompt fix. No new tool needed.

---

## Current Status

All Phase 6 gaps are closed. The CLI agent is feature-complete against the original Python spec.

**Next:** A separate Sinatra web app (`chromatic_web/`) will embed the agent for a browser-based chat interface. Plan to be written in that directory.
