require "json"
require "anthropic"
require_relative "../memory"

class PaletteInput < Anthropic::BaseModel
  required :query, String, doc: "A description of the mood, subject, or color family you want (e.g. 'cool ocean blues', 'warm autumn sunset')"
end

class PaletteTool < Anthropic::BaseTool
  doc "Look up watercolor and gouache color palettes by mood, subject, or color family. Returns the top matching palettes with hex color codes and descriptions."
  input_schema PaletteInput

  @@data ||= JSON.parse(File.read(File.join(__dir__, "..", "data", "palettes.json")))

  def call(input)
    tokens = input.query.downcase.split(/\W+/).reject(&:empty?)

    scored = @@data.map do |palette|
      score = tokens.sum { |t| palette["keywords"].count { |k| k.include?(t) || t.include?(k) } }
      [palette, score]
    end

    top = scored.sort_by { |_, s| -s }.first(3).select { |_, s| s > 0 }
    top = scored.first(3) if top.empty?

    results = top.map do |palette, _|
      SESSION.add_palette(palette["name"])
      "**#{palette["name"]}**\n" \
      "Colors: #{palette["colors"].join("  ")}\n" \
      "#{palette["description"]}"
    end

    results.join("\n\n")
  end
end
