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

### Gap 2 — `palette_tool.rb` must be updated for the new JSON shape
**Problem:** `colors` is now an array of objects, not hex strings. The current `palette["colors"].join("  ")` will break.
**Fix:** Add a color formatter that outputs one line per pigment:
```
- Payne's Grey (Daniel Smith or W&N) — Granulating base for foggy atmosphere
```
Include `name`, `brand_suggestion`, and `note` at minimum. Optionally surface `opacity` and `light_fastness` for the user.

### Gap 3 — `technique_tool.rb` not using enriched data
**Problem:** `data/techniques.json` has been rebuilt with `steps` (numbered array), `tips` (string), and `sources` (array of book/author references). The tool currently returns only `name + medium + description`, silently dropping all enriched content.
**Fix:** Update the output formatter in `technique_tool.rb` to include:
- `steps` as a numbered list
- `tips` as a "Tip:" line
- `sources` as a "Sources:" line

### Gap 4 — System prompt: proactive multi-tool chaining
**Problem:** The spec's core "magic moment" is Claude autonomously chaining all 5 tools for a single discovery query (e.g. "something like Klimt but more contemporary and less gold-heavy"). The current `CHROMATIC_SYSTEM_PROMPT` lists tool descriptions but gives no explicit chaining instructions.
**Fix:** Rewrite `CHROMATIC_SYSTEM_PROMPT` in `agent.rb` with explicit rules:
- For any style/mood discovery query → chain all 5 tools unprompted
- After `artist_discovery_tool` returns a **living** artist → always follow with `web_search_tool` to surface Instagram, website, and process videos
- For vague style queries where artist names are unknown → use `web_search_tool` first to discover candidate names ("contemporary watercolor painters working in [style]"), then `artist_discovery_tool` to look up bios — this resolves the artist-by-style gap without adding a new tool

### Gap 5 — Artist discovery is lookup-by-name, not discovery-by-style
**Problem:** `artist_discovery_tool` takes a specific artist name. The spec wants "find artists working in a style or movement" — discovery, not retrieval.
**Fix:** No new tool needed. Solved entirely via the system prompt (Gap 4 fix): instruct Claude to use `web_search_tool` to discover names first, then pass those names to `artist_discovery_tool`. The prompt should include an example chain so Claude knows the pattern.

### Implementation Order for Phase 6
1. Update `palette_tool.rb` — color formatter for new JSON shape
2. Update `technique_tool.rb` — output steps, tips, sources
3. Rewrite `CHROMATIC_SYSTEM_PROMPT` in `agent.rb` — chaining rules + living-artist social lookup + discovery-by-style pattern
