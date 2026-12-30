---
title: AI Providers
category: Help
icon: hub
order: 18
---

<p>HonyakuAI works with <strong>16 AI providers</strong>, and with any server that speaks the OpenAI format, such as a model on your own computer. Choose one in <strong>Settings → Provider &amp; Model</strong>, paste its API key, and pick a model; <strong>Reload models</strong> fetches the provider's current list. <strong>Show more providers</strong> lists the less common ones.</p>

<h3>Supported Providers</h3>
<p>OpenAI, Anthropic, Google Gemini, Grok, DeepSeek, Mistral AI, Groq, OpenRouter, Together AI, Venice, Cohere, Replicate, Hugging Face, Azure OpenAI, AWS Bedrock, and OpenAI Compatible.</p>

<h3>Choosing a Model</h3>
<ul>
  <li>Models with <strong>tool calling</strong> return translations in a fixed shape, which makes runs the most reliable. Models without it still work.</li>
  <li>Providers with a <strong>prompt cache</strong>, such as Anthropic, OpenAI, Gemini and DeepSeek, make the <a href="#translation-settings" data-doc-go="translation-settings">long conversation</a> much cheaper.</li>
  <li>With OpenRouter and Venice, each model has its <strong>price</strong> under its name: US dollars per million tokens, for the text sent (in) and the text written (out). A range, such as $0.15–0.30, means the price changes with the hour. The other providers don't tell the app their prices.</li>
  <li>Thinking models get room to think in each request; how much depends on the context length.</li>
</ul>

<h3>Your Own Provider or a Local Model</h3>
<p>Choose <strong>Add custom provider…</strong> in the provider list, give it a name and the address of its server, such as <code>http://localhost:5001/v1</code> for KoboldCpp, LM Studio, Ollama or llama.cpp. An API key is optional. Add as many as you like, and rename or remove them from the same list.</p>

<p>Your API keys stay on your device, and chapters go straight from your device to the provider.</p>
