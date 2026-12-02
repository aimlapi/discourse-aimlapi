/* eslint-disable no-undef, no-unused-vars */
// Runs Tavily web search through the AI/ML API tools endpoint.
// Tavily is priced by result, so the run has to carry a cost ceiling.
const MAX_COST_USD = 0.03;
let query;

function invoke(params) {
  query = params.query;

  const result = http.post("https://tools.aimlapi.com/v1/tools/run", {
    headers: {
      Authorization: `Bearer ${secrets.get("aimlapi_api_key")}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      tool: "tavily/search",
      input: { query },
      max_cost_usd: MAX_COST_USD,
    }),
  });

  let data;
  try {
    data = JSON.parse(result.body);
  } catch {
    return { error: `AI/ML API returned status ${result.status}` };
  }

  if (result.status !== 200 || data.is_error || data.error) {
    const message =
      data.error?.message || data.output?.error || "Web search failed";
    return { error: message };
  }

  return llm.truncate(JSON.stringify(data.output), 15000);
}

function details() {
  return "Searched: " + query;
}
