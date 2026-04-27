require "faraday"
require "faraday/retry"
require "json"
require "anthropic"

class ArtLookupInput < Anthropic::BaseModel
  required :query,  String,  doc: "Artist name, artwork title, or subject to search for (e.g. 'Winslow Homer', 'watercolor seascape')"
  optional :limit,  Integer, doc: "Maximum number of results to return (default: 5)"
end

class ArtLookupTool < Anthropic::BaseTool
  doc "Search museum collections (Art Institute of Chicago and the Metropolitan Museum of Art) for artworks by artist, title, or subject. Returns titles, dates, mediums, and image URLs."
  input_schema ArtLookupInput

  AIC_BASE = "https://api.artic.edu/api/v1"
  MET_BASE = "https://collectionapi.metmuseum.org/public/collection/v1"

  def call(input)
    limit   = input.limit || 5
    results = []

    results.concat(search_aic(input.query, limit))
    results.concat(search_met(input.query, limit))

    return "No artworks found for \"#{input.query}\"." if results.empty?

    results.first(limit).map { |r| format_result(r) }.join("\n\n")
  end

  private

  def connection(base_url)
    Faraday.new(url: base_url) do |f|
      f.request  :retry, max: 2, interval: 0.5
      f.response :raise_error
      f.adapter  Faraday.default_adapter
    end
  end

  def search_aic(query, limit)
    conn     = connection(AIC_BASE)
    response = conn.get("/api/v1/artworks/search") do |req|
      req.params["q"]      = query
      req.params["limit"]  = limit
      req.params["fields"] = "id,title,artist_display,date_display,medium_display,image_id"
    end
    data = JSON.parse(response.body)
    (data.dig("data") || []).map do |art|
      image_url = art["image_id"] ? "https://www.artic.edu/iiif/2/#{art["image_id"]}/full/843,/0/default.jpg" : nil
      { source: "AIC", title: art["title"], artist: art["artist_display"],
        date: art["date_display"], medium: art["medium_display"], image_url: image_url }
    end
  rescue StandardError
    []
  end

  def search_met(query, limit)
    conn     = connection(MET_BASE)
    response = conn.get("/search") do |req|
      req.params["q"]             = query
      req.params["hasImages"]     = true
      req.params["medium"]        = "Watercolors"
    end
    data       = JSON.parse(response.body)
    object_ids = (data["objectIDs"] || []).first(limit)

    object_ids.filter_map do |id|
      obj_resp = conn.get("/objects/#{id}")
      obj      = JSON.parse(obj_resp.body)
      { source: "Met", title: obj["title"], artist: obj["artistDisplayName"],
        date: obj["objectDate"], medium: obj["medium"], image_url: obj["primaryImageSmall"].presence }
    rescue StandardError
      nil
    end
  rescue StandardError
    []
  end

  def format_result(r)
    lines = ["**#{r[:title]}** (#{r[:source]})"]
    lines << "Artist: #{r[:artist]}"        if r[:artist] && !r[:artist].empty?
    lines << "Date: #{r[:date]}"            if r[:date]   && !r[:date].empty?
    lines << "Medium: #{r[:medium]}"        if r[:medium] && !r[:medium].empty?
    lines << "Image: #{r[:image_url]}"      if r[:image_url]
    lines.join("\n")
  end
end
