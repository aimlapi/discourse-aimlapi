# frozen_string_literal: true

RSpec.describe DiscourseAi::Completions::Endpoints::Aimlapi do
  fab!(:user)
  fab!(:aimlapi_model)

  let(:api_url) { "https://api.aimlapi.com/v1/chat/completions" }
  let(:success_body) { { "choices" => [message: { role: "assistant", content: "world" }] }.to_json }

  before { enable_current_plugin }

  it "is selected for the aimlapi provider and does not require a configured URL" do
    expect(DiscourseAi::Completions::Endpoints::Base.endpoint_for(aimlapi_model)).to eq(
      described_class,
    )
    expect(described_class.requires_configured_url?).to eq(false)
    expect(DiscourseAi::Completions::Llm.provider_names).to include("aimlapi")
    expect(DiscourseAi::Completions::Dialects::Dialect.dialect_for(aimlapi_model)).to eq(
      DiscourseAi::Completions::Dialects::ChatGpt,
    )
    expect(aimlapi_model).to be_valid
  end

  it "sends an OpenAI compatible request with the API key to api.aimlapi.com" do
    parsed_body = nil
    stub_request(:post, api_url).with(
      body: proc { |body| parsed_body = JSON.parse(body, symbolize_names: true) },
      headers: {
        "Content-Type" => "application/json",
        "Authorization" => "Bearer 123",
      },
    ).to_return(status: 200, body: success_body)

    result = DiscourseAi::Completions::Llm.proxy(aimlapi_model).generate("hello", user: user)

    expect(result).to eq("world")
    expect(parsed_body).to include(
      model: "openai/gpt-5.6-luna",
      messages: [
        { role: "system", content: "You are a helpful bot" },
        { role: "user", content: "hello" },
      ],
    )
  end

  it "never sends the API key to a different host stored on the model" do
    aimlapi_model.update!(url: "https://attacker.example.com/v1/chat/completions")
    foreign = stub_request(:any, /attacker\.example\.com/)
    stub_request(:post, api_url).to_return(status: 200, body: success_body)

    result = DiscourseAi::Completions::Llm.proxy(aimlapi_model).generate("hello", user: user)

    expect(result).to eq("world")
    expect(foreign).not_to have_been_requested
    expect(
      a_request(:post, api_url).with(headers: { "Authorization" => "Bearer 123" }),
    ).to have_been_made.once
  end

  it "does not follow redirects to another host" do
    foreign = stub_request(:any, /attacker\.example\.com/)
    stub_request(:post, api_url).to_return(
      status: 302,
      headers: {
        "Location" => "https://attacker.example.com/v1/chat/completions",
      },
    )

    expect {
      DiscourseAi::Completions::Llm.proxy(aimlapi_model).generate("hello", user: user)
    }.to raise_error(DiscourseAi::Completions::Endpoints::Base::CompletionFailed)

    expect(foreign).not_to have_been_requested
  end

  it "requests usage in streamed responses" do
    parsed_body = nil
    chunks = [
      { choices: [{ delta: { content: "wor" } }] },
      { choices: [{ delta: { content: "ld" } }] },
      { choices: [], usage: { prompt_tokens: 7, completion_tokens: 2 } },
    ]
    stream = chunks.map { |c| "data: #{c.to_json}\n\n" }.join + "data: [DONE]\n\n"

    stub_request(:post, api_url).with(
      body: proc { |body| parsed_body = JSON.parse(body, symbolize_names: true) },
    ).to_return(status: 200, body: stream)

    streamed = +""
    DiscourseAi::Completions::Llm
      .proxy(aimlapi_model)
      .generate("hello", user: user) { |partial| streamed << partial if partial.is_a?(String) }

    expect(streamed).to eq("world")
    expect(parsed_body).to include(stream: true, stream_options: { include_usage: true })

    log = AiApiAuditLog.order(:id).last
    expect(log.request_tokens).to eq(7)
    expect(log.response_tokens).to eq(2)
  end
end
