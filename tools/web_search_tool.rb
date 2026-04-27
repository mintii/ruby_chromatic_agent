require "faraday"
require "faraday/retry"
require "json"
require "anthropic"

class WebSearchInput < Anthropic::BaseModel
  required :query,        String,  doc: "The search query (e.g. 'best watercolor techniques for beginners', 'Zbukvic watercolor workshops')"
  optional :max_results,  Integer, doc: "Number of results to return (default: 5)"
end

class WebSearchTool < Anthropic::BaseTool
  doc "Search the web for art-related information, artist websites, workshops, tutorials, and news. Note: verify any social media handles or contact details directly in the relevant app before use."
  input_schema WebSearchInput

  TAVILY_URL = "https://api.tavily.com/search"

  def call(input)
    api_key = ENV.fetch("TAVILY_API_KEY") { return "TAVILY_API_KEY is not set." }

    conn = Faraday.new do |f|
      f.request  :retry, max: 2, interval: 0.5
      f.response :raise_error
      f.adapter  Faraday.default_adapter
      f.headers["Content-Type"] = "application/json"
    end

    payload = {
      api_key:      api_key,
      query:        input.query,
      max_results:  input.max_results || 5,
      search_depth: "basic"
    }

    response = conn.post(TAVILY_URL, payload.to_json)
    data     = JSON.parse(response.body)
    results  = data["results"] || []

    return "No results found for \"#{input.query}\"." if results.empty?

    disclaimer = "\n\n_Note: Verify any social media handles or contact details directly in the relevant app._"

    formatted = results.map do |r|
      "**#{r["title"]}**\n#{r["url"]}\n#{r["content"]}"
    end.join("\n\n")

    formatted + disclaimer
  rescue StandardError => e
    "Web search error: #{e.message}"
  end
end
