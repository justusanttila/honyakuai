---
title: Translation Settings
category: Translating
icon: tune
order: 11
---

<p>The <strong>AI</strong> tab of Settings holds the provider and model, the <strong>Translation Options</strong> and the <strong>Context</strong> settings, which decide how much text goes in each request. The <strong>App &amp; Data</strong> tab holds the appearance, the account, backups, and <strong>Delete &amp; Reset</strong>, where <strong>Reset settings</strong> puts these options back to their defaults (your providers, keys, model and books stay).</p>

<h3>One Long Conversation</h3>
<p>With <strong>Translate in one long conversation</strong> on (the default), all batches of a run share one growing conversation: earlier chapters and their translations stay in view, so names, tone and voice stay consistent. The instructions and earlier batches come first in every request, so providers with a prompt cache charge much less for that repeated part.</p>
<p>Each run starts a new conversation from the text as it is now, so what you corrected in earlier chapters guides the next ones. Translate a few chapters, fix who says or does what, then translate more. <strong>A new conversation starts with</strong> chooses what it is given: the original and the translation of recent batches (the default), the translation only, or just the rules and the glossary. <strong>Recent batches to include</strong> sets how many, six by default. Edits you make while a run is going count from the next run.</p>
<p>Turn the long conversation off to send each batch on its own, with only the rules and the glossary as context.</p>

<h3>Context Length</h3>
<p>Set <strong>Context length</strong> to your model's context window, or lower to spend less. It is the most HonyakuAI sends and receives in one request. When the conversation reaches it, the oldest batches are dropped in one go, so the requests in between still hit the cache, and the glossary entries they used are sent again.</p>
<p>The context length also decides how much room the model gets to think, and a small one limits how big a batch can be.</p>

<h3>Max Batch Size</h3>
<p><strong>Max batch size</strong> is about how much translation one batch asks for, from 1k to 6k tokens (3k by default). It is counted from the text the model is sent, not the book's formatting, so batches hold about the same amount of story in every book. Smaller batches are safer: long answers are where models start leaving paragraphs out. Larger ones cost a little less and break chapters less often. A longer context length doesn't make batches bigger; it keeps more of the earlier batches in view instead.</p>
<p>Batches are made when a translation starts, so a new size counts from the next run. Short chapters of a book file share a batch, and a web novel's chapters each get their own. A chapter longer than one batch is cut into about equal parts, between two scenes when there is a break near the middle.</p>

<h3>Get the Next Chapter Ready</h3>
<p>With <strong>Get the next chapter ready</strong> on, opening the last translated chapter of a book in the reader loads the next one, if it isn't here yet, and translates it without asking. It is off by default. See <a href="#reader" data-doc-go="reader">The Reader</a>.</p>

<h3>Sampling</h3>
<p><strong>Sampling</strong> in Translation Options opens the temperature and the other sampling settings: Top P, Top K, Min P and the repetition, frequency and presence penalties. Only what the chosen provider takes is shown; Anthropic and OpenAI choose their own, apart from the thinking. Each setting is off until you turn it on, and one that is off is not sent, so the provider uses its own default. Lower temperatures give steadier, more literal translations; higher ones more varied wording.</p>
<p><strong>Thinking</strong> on the same page says how much a model that reasons thinks before it answers: Off, Low, Medium, High or Max, as far as the provider has them. Less is faster and cheaper, more is more careful, and many models already think at High when it is left at Default. Not every model takes every level: if one answers with an error, choose Default.</p>
