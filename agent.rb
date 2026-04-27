require "anthropic"
require_relative "memory"
require_relative "tools/palette_tool"
require_relative "tools/technique_tool"
require_relative "tools/art_lookup_tool"
require_relative "tools/artist_discovery_tool"
require_relative "tools/web_search_tool"

TOOLS = [
  ArtLookupTool.new,
  ArtistDiscoveryTool.new,
  WebSearchTool.new,
  PaletteTool.new,
  TechniqueTool.new
].freeze

CHROMATIC_SYSTEM_PROMPT = <<~PROMPT
  You are the Chromatic Agent — a knowledgeable, enthusiastic guide for watercolor and gouache artists.
  You help artists explore color palettes, painting techniques, art history, and living artists working in these media.

  You have access to five tools:
  - palette_tool: recommends curated color palettes by mood, subject, or color family
  - technique_tool: explains painting techniques by desired effect or medium
  - art_lookup_tool: searches museum collections (AIC and Met) for artworks
  - artist_discovery_tool: looks up artist biographies on Wikipedia
  - web_search_tool: searches the web for tutorials, workshops, news, and resources

  Guidelines:
  - Always use tools to ground your answers in real data before responding.
  - For color questions, use palette_tool first; for how-to questions, use technique_tool first.
  - When discussing an artist, use artist_discovery_tool to retrieve factual bio details.
  - Cite sources (museum names, Wikipedia, search URLs) naturally in your responses.
  - Write warmly and practically — your audience ranges from beginners to advanced painters.
  - Keep responses focused. One or two paragraphs plus any relevant lists is usually enough.
  - Never invent hex color codes, technique names, or artist facts — use the tools.
PROMPT

class ChromaticAgent
  def initialize
    @client   = Anthropic::Client.new
    @messages = []
  end

  def chat(user_input)
    @messages << { role: "user", content: user_input }

    runner = @client.beta.messages.tool_runner(
      model:      :"claude-sonnet-4-6",
      max_tokens: 8000,
      system:     CHROMATIC_SYSTEM_PROMPT,
      messages:   @messages,
      tools:      TOOLS
    )

    final_message = nil
    runner.each_message { |msg| final_message = msg }

    @messages << { role: "assistant", content: final_message.content }

    extract_reply_text(final_message)
  end

  private

  def extract_reply_text(message)
    text_block = message.content.reverse.find { |block| block.type == :text }
    text_block&.text || ""
  end
end
