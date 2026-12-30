---
title: Checks & Failed Batches
category: Translating
icon: fact_check
order: 10
---

<p>Every batch is checked as soon as it is translated. Paragraphs that are fine are saved, and the model is asked again for the ones that are not before HonyakuAI gives up on them.</p>

<h3>What Is Checked</h3>
<ul>
  <li><strong>Missing pages</strong> and <strong>lost paragraphs</strong>: every paragraph of the original has to come back.</li>
  <li><strong>Cut-off answers</strong>, when the model stopped before the end.</li>
  <li><strong>Untranslated text left over</strong> in the original language.</li>
  <li><strong>Length</strong>: a translation much shorter or longer than expected.</li>
  <li><strong>Glossary</strong>: a term in the original whose translation wasn't used, including the built-in words for siblings, such as onee-chan. A family name on its own is checked against the family name's entry, not every relative's, and a term of one kanji or only hiragana, which is often an ordinary word, only where a word such as さん follows it. Another form of the same English word counts as used, such as "subjugated" for "subjugation", except in names. The whole of a term has to be there: "magic" doesn't do for "magic stone", nor "goblin" for "gob". A person's full name may be shortened. An entry with a slash, such as "bonus/modifier", allows either.</li>
  <li><strong>Translations one paragraph off</strong>: a stretch where the translations seem to belong to the paragraph beside them, judged by quotation marks, questions, numbers, names and length. <strong>Move…</strong> on the note puts them right.</li>
  <li><strong>Repeated text</strong>: a paragraph that repeats the translation from just before it.</li>
  <li><strong>Broken characters</strong> a provider sent as "?" boxes.</li>
</ul>
<p>Paragraphs with a problem are marked in the <a href="#review" data-doc-go="review">Review tab</a>, where you can fix them, translate them again, or ignore the warning. A chapter is checked again after each edit and when you open it there, so its notes follow your glossary as it is now.</p>

<h3>When a Batch Fails</h3>
<p>A batch that still fails after its retries is reported with the reason, such as the provider's own error message, and the run goes on with the next batch. Tap <strong>Retry</strong> to try the failed batches again: only the paragraphs still missing are asked for. A chapter you translate again keeps its old translation wherever the new one fails. If the connection drops, the run waits for it to come back instead of failing.</p>
