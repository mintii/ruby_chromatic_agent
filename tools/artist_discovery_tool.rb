require "mediawiki_api"
require "faraday"
require "faraday/retry"
require "json"
require "anthropic"
require_relative "../memory"

class ArtistDiscoveryInput < Anthropic::BaseModel
  required :artist_name, String, doc: "Full or partial name of the artist to look up (e.g. 'John Singer Sargent', 'Paul Cezanne')"
end

class ArtistDiscoveryTool < Anthropic::BaseTool
  doc "Look up biographical information about artists on Wikipedia. Returns a summary of the artist's life, medium, and style. Detects whether the artist is living."
  input_schema ArtistDiscoveryInput

  SKIP_PATTERNS = [
    /\(disambiguation\)/i,
    /^list of/i,
    /^index of/i
  ].freeze

  PAINTER_TERMS = %w[painter watercolorist watercolor artist gouache illustrator].freeze

  def call(input)
    name   = input.artist_name.strip
    client = MediawikiApi::Client.new("https://en.wikipedia.org/w/api.php")

    results = client.search(name, srlimit: 5)
    pages   = results.data["search"] || []

    page = pages.find { |p| candidate?(p["title"]) }
    return "No Wikipedia article found for \"#{name}\"." unless page

    title   = page["title"]
    summary = fetch_summary(title)
    return "Could not retrieve article for \"#{title}\"." unless summary

    living  = living_artist?(client, title)
    SESSION.add_artist(title)

    lines = ["**#{title}**"]
    lines << "(Living artist)" if living
    lines << ""
    lines << summary
    lines.join("\n")
  rescue StandardError => e
    "Error looking up artist: #{e.message}"
  end

  private

  def candidate?(title)
    SKIP_PATTERNS.none? { |pat| title.match?(pat) }
  end

  def fetch_summary(title)
    conn = Faraday.new(url: "https://en.wikipedia.org") do |f|
      f.request  :retry, max: 2, interval: 0.5
      f.response :raise_error
      f.adapter  Faraday.default_adapter
    end
    resp    = conn.get("/api/rest_v1/page/summary/#{URI.encode_www_form_component(title)}")
    data    = JSON.parse(resp.body)
    extract = data["extract"] || ""
    return nil if extract.empty?

    painter = PAINTER_TERMS.any? { |t| extract.downcase.include?(t) }
    painter ? extract : nil
  rescue StandardError
    nil
  end

  def living_artist?(client, title)
    result = client.query(prop: "categories", titles: title,
                          clcategories: "Category:Living people", cllimit: 1)
    pages  = result.data["pages"] || {}
    pages.values.any? { |p| (p["categories"] || []).any? { |c| c["title"] == "Category:Living people" } }
  rescue StandardError
    false
  end
end
