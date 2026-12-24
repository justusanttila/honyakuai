---
title: Glossary
category: Translating
icon: spellcheck
order: 9
---

<p>Each series has a <strong>glossary</strong>: names, places, skills and other terms, each with the translation to use and, when known, its reading, a character's gender and notes. Every book in the series follows it, which is what keeps a character's name the same in chapter 1 and chapter 300.</p>

<h3>How Entries Get There</h3>
<ul>
  <li>While translating, the model adds new names and terms it meets to the series' glossary. A family name gets an entry of its own when the characters' entries don't give its translation. Readings the author printed over a name, and a character's gender once the text shows it, are filled in where the entry has none; the translation you chose is never changed. An entry you correct during a run counts from its next batch on.</li>
  <li>You can add an entry yourself with <strong>Add Entry</strong>, and edit or delete any entry.</li>
  <li><strong>Import glossary</strong> reads a YAML file, such as one exported from another series; terms the series already has are skipped.</li>
</ul>

<p>Japanese honorifics and words such as onii-chan, onee-chan and aniki are built in for every series. To have one translated differently, add your own entry for the same term: it goes before the built-in one. A series that drops <a href="#languages" data-doc-go="languages">honorifics</a> doesn't use them.</p>

<h3>Opening the Glossary</h3>
<p>Choose the glossary button at the top of a book's Translate, Review and Assistant tabs, or <strong>Glossary…</strong> from the series' menu in the Library. Search entries at the top, and use <strong>Export glossary</strong> to save it as a YAML file.</p>

<h3>How It Is Used</h3>
<p>Only the entries for terms that appear in a batch go with that batch, and only when they are new or changed, so a long glossary doesn't fill up the request. After a translation, the checks note a glossary term that wasn't used; see <a href="#checks" data-doc-go="checks">Checks &amp; Failed Batches</a>.</p>

<div class="tip-box">
  <strong>💡 Tip:</strong> To rename a character everywhere after the fact, change the glossary entry and then ask the <a href="#assistant" data-doc-go="assistant">assistant</a> to use the new name in the chapters already translated.
</div>
