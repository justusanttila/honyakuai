---
title: Translation Settings
category: Translating
icon: tune
order: 11
---

<p>The <strong>Translation Options</strong> in Settings decide how much text goes in each request.</p>

<h3>One Long Conversation</h3>
<p>With <strong>Translate in one long conversation</strong> on (the default), all of a book's batches share one growing conversation: earlier chapters and their translations stay in view, so names, tone and voice stay consistent. The instructions and earlier batches come first in every request, so providers with a prompt cache charge much less for that repeated part.</p>
<p>Turn it off to send each batch on its own, with only the rules, the glossary and the <strong>Recent batches to include</strong> as context.</p>

<h3>Context Length</h3>
<p>Set <strong>Context length</strong> to your model's context window, or lower to spend less. It is the most HonyakuAI sends and receives in one request. When the conversation reaches it, the oldest batches are dropped in one go, so the requests in between still hit the cache, and the glossary entries they used are sent again.</p>
<p>The context length also decides how big a batch is and how much room the model gets to think. Books added after you change it get batches of the new size; books already added keep theirs.</p>

<h3>Temperature</h3>
<p>Lower values give steadier, more literal translations; higher ones more varied wording.</p>
