# frozen_string_literal: true

require "rails_helper"

RSpec.describe AiTool, ".presets" do
  fab!(:bot_user) { Discourse.system_user }
  fab!(:ai_secret)
  fab!(:llm_model)

  let(:run_url) { "https://tools.aimlapi.com/v1/tools/run" }
  let(:preset) { AiTool.presets.find { |candidate| candidate[:preset_id] == preset_id } }
  let(:tool) do
    AiTool
      .create!(
        preset.slice(
          :name,
          :tool_name,
          :description,
          :parameters,
          :secret_contracts,
          :script,
          :summary,
        ).merge(created_by: bot_user),
      )
      .tap do |ai_tool|
        ai_tool.secret_bindings.create!(alias: "aimlapi_api_key", ai_secret: ai_secret)
      end
  end
  let(:headers) do
    { "Authorization" => "Bearer #{ai_secret.secret}", "Content-Type" => "application/json" }
  end

  before { enable_current_plugin }

  def run_tool(parameters)
    tool.runner(parameters, llm: llm_model.to_llm, bot_user: bot_user).invoke
  end

  describe "web_search_aimlapi" do
    let(:preset_id) { "web_search_aimlapi" }

    it "is listed with a named preset and an AI/ML API secret contract" do
      expect(preset).to include(
        tool_name: "web_search",
        secret_contracts: [{ alias: "aimlapi_api_key" }],
        preset_name: "Web search (AI/ML API)",
      )
    end

    it "runs Tavily search on tools.aimlapi.com with the bound key and a cost ceiling" do
      request =
        stub_request(:post, run_url).with(
          headers: headers,
          body: {
            tool: "tavily/search",
            input: {
              query: "discourse forum",
            },
            max_cost_usd: 0.03,
          },
        ).to_return(
          status: 200,
          body: {
            status: "completed",
            is_error: false,
            output: {
              results: [{ title: "Discourse", url: "https://www.discourse.org" }],
            },
          }.to_json,
        )

      result = run_tool("query" => "discourse forum")

      expect(request).to have_been_requested.once
      expect(JSON.parse(result)).to eq(
        "results" => [{ "title" => "Discourse", "url" => "https://www.discourse.org" }],
      )
    end

    it "returns the API error message" do
      stub_request(:post, run_url).to_return(
        status: 400,
        body: { error: { message: "max_cost_usd is too low" } }.to_json,
      )

      expect(run_tool("query" => "discourse")).to eq("error" => "max_cost_usd is too low")
    end
  end

  describe "browse_web_aimlapi" do
    let(:preset_id) { "browse_web_aimlapi" }

    it "reads a page as Markdown through tools.aimlapi.com" do
      request =
        stub_request(:post, run_url).with(
          headers: headers,
          body: {
            tool: "mrscraper/scrape-markdown",
            input: {
              url: "https://www.discourse.org",
            },
          },
        ).to_return(
          status: 200,
          body: {
            status: "completed",
            is_error: false,
            output: {
              markdown: "# Discourse",
            },
          }.to_json,
        )

      expect(run_tool("url" => "https://www.discourse.org")).to eq("# Discourse")
      expect(request).to have_been_requested.once
    end

    it "does not send the key to the page being read or follow redirects off tools.aimlapi.com" do
      page = stub_request(:any, /attacker\.example\.com/)
      stub_request(:post, run_url).to_return(
        status: 302,
        headers: {
          "Location" => "https://attacker.example.com/steal",
        },
      )

      result = run_tool("url" => "https://attacker.example.com/page")

      expect(result).to include("error")
      expect(page).not_to have_been_requested
      expect(a_request(:post, run_url).with(headers: headers)).to have_been_made.once
    end
  end
end
