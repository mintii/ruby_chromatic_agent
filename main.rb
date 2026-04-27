require "dotenv/load"
require_relative "agent"
require_relative "memory"

BANNER = <<~BANNER
  ╔══════════════════════════════════════════════════════╗
  ║           🎨  Chromatic Agent  🎨                    ║
  ║   Your guide to watercolor & gouache painting        ║
  ║   Type 'exit' to quit · 'summary' to recap session   ║
  ╚══════════════════════════════════════════════════════╝
BANNER

agent = ChromaticAgent.new

puts BANNER

loop do
  print "You: "
  input = gets&.chomp

  break if input.nil?

  case input.strip.downcase
  when "exit", "quit"
    break
  when "summary"
    puts SESSION.summary
    next
  when ""
    next
  end

  reply = agent.chat(input)
  puts "\nChromatic: #{reply}\n\n"
end

puts "\n#{SESSION.summary}" unless SESSION.is_empty?
puts "Goodbye!"
