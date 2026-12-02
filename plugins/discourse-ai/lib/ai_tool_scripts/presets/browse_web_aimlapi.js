/* eslint-disable no-undef, no-unused-vars */
// Reads a page as Markdown through the AI/ML API tools endpoint.
let url;

function invoke(params) {
  url = params.url;

  const result = http.post("https://tools.aimlapi.com/v1/tools/run", {
    headers: {
      Authorization: `Bearer ${secrets.get("aimlapi_api_key")}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      tool: "mrscraper/scrape-markdown",
      input: { url },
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
      data.error?.message || data.output?.error || "Failed to read the page";
    return { error: message };
  }

  // truncates to 15000 tokens
  return llm.truncate(data.output?.markdown || "", 15000);
}

function details() {
  return "Read: " + url;
}
