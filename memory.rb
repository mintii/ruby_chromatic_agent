class SessionMemory
  def initialize
    @artists    = []
    @palettes   = []
    @techniques = []
    @styles     = []
  end

  def add_artist(name)
    @artists << name unless @artists.include?(name)
  end

  def add_palette(name)
    @palettes << name unless @palettes.include?(name)
  end

  def add_technique(name)
    @techniques << name unless @techniques.include?(name)
  end

  def add_style(name)
    @styles << name unless @styles.include?(name)
  end

  def is_empty?
    @artists.empty? && @palettes.empty? && @techniques.empty? && @styles.empty?
  end

  def to_h
    { artists: @artists, palettes: @palettes, techniques: @techniques, styles: @styles }
  end

  def reset!
    @artists    = []
    @palettes   = []
    @techniques = []
    @styles     = []
  end

  def summary
    return "No topics explored yet in this session." if is_empty?

    lines = ["Session Summary:"]
    lines << "  Artists:    #{@artists.join(', ')}"    unless @artists.empty?
    lines << "  Palettes:   #{@palettes.join(', ')}"   unless @palettes.empty?
    lines << "  Techniques: #{@techniques.join(', ')}" unless @techniques.empty?
    lines << "  Styles:     #{@styles.join(', ')}"     unless @styles.empty?
    lines.join("\n")
  end
end

SESSION = SessionMemory.new
