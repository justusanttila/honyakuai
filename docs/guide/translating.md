---
title: Translating a Book
category: Translating
icon: translate
order: 7
---

<p>Open a book and tap <strong>Translate</strong>. The <strong>Translate</strong> tab lists the book's chapters, 50 to a page, and opens on the page where translating left off. Translated chapters are ticked. Two bars above the list show how many of the loaded chapters are translated, and how many of the site's are loaded.</p>

<h3>Choose Chapters</h3>
<ul>
  <li>Tap chapters to select them, or use <strong>Select all</strong>.</li>
  <li><strong>From–to…</strong> selects the untranslated chapters in a range, such as 11 to 40.</li>
  <li>The ✏️ on a row edits that chapter's translated title by hand.</li>
</ul>
<p>Above the button, an estimate says about how many tokens of translation the selected chapters ask for. Thinking comes on top, and how much a model thinks depends on the model.</p>

<p>Then tap <strong>Start translation</strong>. Chapters are sent in batches, and a chapter whose title isn't translated yet gets its title in the same request as its text. Titles that are translated already, or that you wrote yourself, stay. The progress bar counts paragraphs: it moves each time the AI finishes one, and 100% is all the paragraphs you chose. While the model thinks it stands still. Some models send a whole batch at once, and then the bar goes by how long the batches before took. A run panel shows the batch being translated and how long the run has taken. When the run ends, its card shows the tokens sent and received, and how many of those received went to thinking and how many to writing.</p>

<h3>Keep Browsing</h3>
<p>A running translation doesn't hold you on its screen. Open other books, read, or import while it works; a small bar at the bottom of every page shows the run and opens it with a tap. Only the chapters still to be translated are locked.</p>

<p>With OpenRouter and Venice, the card at the end of a run also shows what it <strong>cost</strong>, and the average for a chapter when it translated several.</p>

<h3>The Queue</h3>
<p>To translate several books, one after another, choose chapters in another book and tap <strong>Add to queue</strong>, or use <strong>Queue untranslated</strong> in the chapter list's ⋮ menu. Chapters waiting in the queue are coloured in the list. <strong>Stop</strong> pauses the queue, and a paused queue is kept until you start it again, even after the app is closed. A book that fails is flagged and the queue moves on. A queued book's page says how many books go before it, whether the queue is paused, or why its run failed, with <strong>Resume</strong> or <strong>Retry</strong> beside it.</p>

<h3>In the Background on Android</h3>
<p>With <strong>Keep working in the background</strong> on in Settings, translations, imports and translating titles go on with the screen off or the app closed, behind a notification, and a second notification tells you when they finish. A next chapter that HonyakuAI <a href="#reader" data-doc-go="reader">gets ready by itself</a> has one only when it fails or is paused. If Android's battery saving keeps stopping runs, Settings offers to let HonyakuAI run unrestricted.</p>
