# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "ruby_llm/mcp"

# ========= CONFIG =========
OLLAMA_URL = URI("http://localhost:11434/api/chat")
MODEL = "qwen2.5:7b"

# ========= LLM Helper =========
def ask_ollama(prompt, model: MODEL)
  http = Net::HTTP.new(OLLAMA_URL.host, OLLAMA_URL.port)
  req = Net::HTTP::Post.new(OLLAMA_URL)
  req["Content-Type"] = "application/json"
  req.body = {
    model: model,
    messages: [{ role: "user", content: prompt }],
    stream: false
  }.to_json

  res = http.request(req)
  JSON.parse(res.body).dig("message", "content")
end

# ========= Safe JSON Extract =========
def extract_json(text)
  json = text[text.index("{")..text.rindex("}")]
  JSON.parse(json)
end

# ========= MCP Client (HTTP Server on port 3000) =========
ado_mcp = RubyLLM::MCP.client(
  name: "custom-mcp-server",
  transport_type: :streamable_http,
  config: {
    url: "http://localhost:3000/mcp"
  }
)

# ========= Tools ที่มีใน server =========
llm_tools = ado_mcp.tools  # มีแค่ 2 tools ตามที่ server ให้มา

# ========= Helper =========
def extract_text(result)
  return "" unless result
  return result.content.map { |c| c[:text] }.join("\n") if result.respond_to?(:content) && result.content
  result.to_s
end

def call_tool(ado_mcp, tool_name, args = {})
  tool = ado_mcp.tools.find { |t| t.name == tool_name }
  raise "Tool #{tool_name} not found!" unless tool
  extract_text(tool.call(args))
end

# ========= User Request =========
user_request = " ช่วยเเสดงสถานะ Server ตอนนี้ เเละสร้าง Post เกี่ยวกับสถานะ Server "

# ========= Ask LLM to choose tool =========
choose_tool_prompt = <<~PROMPT
คุณคือระบบเลือก MCP Tool

กฎสำคัญ:
- ตอบเป็น JSON เท่านั้น
- ห้ามมีคำอธิบาย
- ห้ามมีข้อความก่อนหรือหลัง JSON

Tools ที่มี:
#{llm_tools.map(&:name).join("\n")}

คำสั่งผู้ใช้:
"#{user_request}"

รูปแบบคำตอบ:
{"tool":"<tool_name>","args":{}}
PROMPT

puts "\n=== LLM selecting tool ==="
llm_decision = ask_ollama(choose_tool_prompt)
puts llm_decision

decision = extract_json(llm_decision)
selected_tool = decision["tool"]
selected_args = decision["args"] || {}

puts "\n>>> Selected Tool: #{selected_tool}"
puts ">>> Args: #{selected_args}"

# ========= Call the MCP Tool =========
raw_result = call_tool(ado_mcp, selected_tool, selected_args)

puts "\n=== Raw MCP Result ==="
puts raw_result

# ========= Summarize =========
summary_prompt = <<~SUMMARY
สรุปข้อมูลเป็นภาษาไทย แบบอ่านง่าย:
#{raw_result}
SUMMARY

summary = ask_ollama(summary_prompt)

puts "\n=== Final Summary ==="
puts summary
