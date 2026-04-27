require "json"
require "anthropic"
require_relative "../memory"

class TechniqueInput < Anthropic::BaseModel
  required :query,  String, doc: "A description of the effect or challenge you want to achieve (e.g. 'soft sky', 'sharp edges', 'texture for bark')"
  optional :medium, String, doc: "Filter by medium: 'watercolor', 'gouache', or 'both'. Omit to return results across all media."
end

class TechniqueTool < Anthropic::BaseTool
  doc "Look up watercolor and gouache painting techniques by desired effect or subject. Returns the top matching techniques with descriptions."
  input_schema TechniqueInput

  @@data ||= JSON.parse(File.read(File.join(__dir__, "..", "data", "techniques.json")))

  def call(input)
    tokens = input.query.downcase.split(/\W+/).reject(&:empty?)
    medium_filter = input.medium&.downcase

    pool = if medium_filter && %w[watercolor gouache].include?(medium_filter)
      @@data.select { |t| t["medium"] == medium_filter || t["medium"] == "both" }
    else
      @@data
    end

    scored = pool.map do |technique|
      score = tokens.sum { |t| technique["keywords"].count { |k| k.include?(t) || t.include?(k) } }
      [technique, score]
    end

    top = scored.sort_by { |_, s| -s }.first(3).select { |_, s| s > 0 }
    top = scored.first(3) if top.empty?

    results = top.map do |technique, _|
      SESSION.add_technique(technique["name"])
      "**#{technique["name"]}** (#{technique["medium"]})\n#{technique["description"]}"
    end

    results.join("\n\n")
  end
end
