require "json"
require "anthropic"
require_relative "../memory"

class TechniqueInput < Anthropic::BaseModel
  required :query,  String, doc: "A description of the effect or challenge you want to achieve (e.g. 'soft sky', 'sharp edges', 'texture for bark')"
  optional :medium, String, doc: "Filter by medium: 'watercolor', 'gouache', or 'both'. Omit to return results across all media."
end

class TechniqueTool < Anthropic::BaseTool
  doc "Look up watercolor and gouache painting techniques by desired effect or subject. Returns the top matching techniques with step-by-step instructions, tips, and source references."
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

    top.map do |technique, _|
      SESSION.add_technique(technique["name"])
      format_technique(technique)
    end.join("\n\n---\n\n")
  end

  private

  def format_technique(t)
    lines = ["**#{t["name"]}** (#{t["medium"]})", t["description"], ""]

    if t["steps"]&.any?
      lines << "**Steps:**"
      t["steps"].each_with_index { |step, i| lines << "#{i + 1}. #{step}" }
      lines << ""
    end

    lines << "**Tip:** #{t["tips"]}" if t["tips"]

    if t["sources"]&.any?
      lines << ""
      lines << "**Sources:** #{t["sources"].join(" · ")}"
    end

    lines.join("\n")
  end
end
