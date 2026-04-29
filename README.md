# Chromatic Agent

A conversational Ruby CLI that acts as your creative research companion for watercolor and gouache painting. Ask it about color palettes, art techniques, artists, styles, or movements — and it will connect the dots back to your practice.

Built with the [Anthropic Ruby SDK](https://github.com/anthropics/anthropic-sdk-ruby) and Claude.

---

## What It Does

Chromatic is not an encyclopedia. It's a well-read art-world friend who always ends with *what to try next*. Ask it anything in the neighborhood of painting and it will:

- Pull curated **color palettes** with named artist-grade pigments, brands, opacity, and lightfastness ratings
- Suggest **techniques** with step-by-step instructions and book references
- Search the **Art Institute of Chicago** and **Met Museum** collections for real examples
- Look up **artist biographies** from Wikipedia
- Search the web for **contemporary artists**, Instagram handles, process videos, and workshops

When you ask a discovery question like *"find me something like Egon Schiele but in watercolor"*, it automatically chains all five tools and presents a complete picture — palette, technique, artists to follow, and links to actual works.

---

## Setup

**Prerequisites:** Ruby 3.1+, Bundler

```bash
bundle install
```

Create a `.env` file in the project root:

```
ANTHROPIC_API_KEY=your_key_here
TAVILY_API_KEY=your_key_here
```

- Get an Anthropic API key at [console.anthropic.com](https://console.anthropic.com)
- Get a Tavily API key at [tavily.com](https://tavily.com) (used for web search)

---

## Running

```bash
ruby main.rb
```

You'll see a welcome banner and a `You:` prompt. Just start talking.

**Special commands:**

| Command | What it does |
|---------|-------------|
| `summary` | Print a recap of everything explored this session |
| `exit` or `quit` | End the session (summary prints automatically if anything was explored) |

---

## Example Conversations

```
You: I've been really into muted, earthy tones lately. What palette would work?

You: Who are some contemporary watercolor painters working in a loose, gestural style?

You: Show me everything about wet-on-wet technique.

You: I want to paint like the Hudson River School but in gouache — where do I start?
```

---

## Project Structure

```
main.rb                   # Terminal REPL and session loop
agent.rb                  # ChromaticAgent class, tools list, system prompt
memory.rb                 # SessionMemory — tracks artists, palettes, techniques, styles
tools/
  palette_tool.rb         # Curated palette lookup from local JSON data
  technique_tool.rb       # Technique lookup with medium filter (watercolor/gouache/both)
  art_lookup_tool.rb      # Art Institute of Chicago + Met Museum APIs
  artist_discovery_tool.rb # Wikipedia artist biographies
  web_search_tool.rb      # Tavily web search
data/
  palettes.json           # Curated palette data
  techniques.json         # Curated technique data
```

---

## How It Works

The agent runs two nested loops:

1. **Outer loop** (`main.rb`): one iteration per message you type, building up the conversation history
2. **Inner loop** (SDK `tool_runner`): automatically handles chains of tool calls within a single response — so when Chromatic needs to call four tools to answer your question, it does so without you having to wait or re-prompt

Every tool is a subclass of `Anthropic::BaseTool`. The SDK handles marshalling inputs and outputs; each tool just implements a `call(input)` method and returns a result.

---

## Dependencies

| Gem | Purpose |
|-----|---------|
| `anthropic` | Anthropic Ruby SDK — LLM + tool runner |
| `faraday` | HTTP client for museum APIs and Tavily |
| `faraday-retry` | Automatic retry on transient failures |
| `mediawiki_api` | Wikipedia artist lookups |
| `dotenv` | Load API keys from `.env` |
