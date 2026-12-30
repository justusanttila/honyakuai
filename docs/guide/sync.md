---
title: Sync
category: Your Data
icon: sync
order: 18
---

<p>Sync keeps your library the same on all your devices, such as your phone and your computer, through your <strong>anttila.dev account</strong>: the same account Slugger and ChapterAI use. It needs an <strong>Anttila Sync</strong> subscription, €9 a year for every anttila.dev app on the account, with the first 7 days free; see <a href="#sync-plan" data-doc-go="sync-plan">Free Version &amp; Sync</a>.</p>

<h3>What Syncs</h3>
<p>Your series and shelves, books, translations, glossaries and pictures, with the review notes, bookmarks, chapter summaries, the place you were reading, which novels you follow, and your favorite voices and pronunciations for <a href="#listening" data-doc-go="listening">listening</a>. Your API keys, the app's settings, downloaded voices and your chats with the AI stay on each device.</p>

<h3>Books on a New Device</h3>
<p>A device that starts syncing lists your whole library right away: every series and book, with its cover and where you were reading. A book's chapters and translations come down when you open it, so a new phone doesn't fill up with books you aren't reading. Books not on the device yet show a cloud mark.</p>
<p>You don't have to wait for a long book. Its chapters come starting from the place you were reading, and <strong>Read</strong> opens the book as soon as that chapter is here, while the book's page shows how many have come. A chapter still on its way says so in the reader and in <strong>Contents</strong>, and its text appears by itself; go to a later chapter and the ones around it come next.</p>
<p>To free space on a device, open a book's <strong>⋮</strong> menu and choose <strong>Book settings</strong>, then <strong>Remove download…</strong>. The book stays in your library and in the cloud, and opening it downloads it again. Deleting a book deletes it on every device and in the cloud. If another device translated, edited or read the book after it was deleted, the book comes back everywhere with that work, as it does when you import it again; work from before the deletion goes with it.</p>
<p>A web novel's Japanese text is uploaded only where it is translated, with its translation: each device downloads the rest from Syosetu or Kakuyomu when it needs it. Each paragraph syncs on its own, so an edit sends only that paragraph. An EPUB's text syncs with the book.</p>

<h3>Space</h3>
<p>Your account has <strong>1 GB of space</strong> with Anttila Sync (2 GB with Slugger Collab), shared by every anttila.dev app you sync. A translated web novel of a few million characters takes about 5 to 10 MB. Books nobody has opened for a while are moved to cheaper storage on the server by themselves; they open the same as before. The account card shows how full your space is and warns you at 80%. At 90% pictures stop syncing, and the rest of your space is kept for text, which keeps syncing until text alone fills it; then changes wait on your devices until there is room. Deleting a book frees its space at once. Extra space is €5 a year for each 5 GB: from 80% full the card offers <strong>Add 5 GB</strong>, and before that it is under <strong>More space</strong>. <strong>Remove 5 GB</strong> takes 5 GB off again from the next renewal. In HonyakuAI from Google Play or the App Store the store sells 5, 10 or 20 GB more at its own prices, and you change or cancel it in the store. Extra space counts while your plan runs.</p>
<p>If your plan ends, your books stay in the cloud for a year after it ended, and the account card says until when; renewing within that year picks up where you left off. The copies on your devices stay either way.</p>

<h3>Setting It Up</h3>
<ol>
  <li>In <strong>Settings → App &amp; Data → anttila.dev account</strong>, tap <strong>Sign in or create account</strong>.</li>
  <li>Tap <strong>Subscribe</strong> and pay in the page that opens, then come back and tap <strong>Done</strong>. An account that already has Anttila Sync from another anttila.dev app syncs right away.</li>
  <li>On your first device, save the <strong>recovery code</strong> it shows. Without it, losing every device loses the synced copy of your library.</li>
  <li>On each further device, sign in with the same account. Approve the new device on one that already syncs by checking that both show the same code, or use your recovery code.</li>
</ol>
<p>If you imported the same book on two devices before they synced, it comes together as one book, and what is translated on either stays.</p>

<h3>Encrypted on Your Device</h3>
<p>Everything is encrypted on your device before it is uploaded, book titles included, and the keys never leave your devices. The server only stores data it can't read, so nobody but you can read your library, the developer included.</p>
<p>The library syncs when you open the app or come back to it, and every two minutes while it is open. When that takes more than a moment, <strong>Syncing…</strong> stands beside the Library title, and <strong>Offline</strong> when the cloud can't be reached; where there is no room, only the icon shows. The account card shows when your library last synced. Offline, changes wait and sync when the connection is back. Signing out keeps your books on the device: it first stops a translation run or web novel import, keeping what is already translated or downloaded, and syncs once more before signing out.</p>

<h3>Several Accounts on One Device</h3>
<p>Each account that signs in on a device keeps its own books, series, glossaries and library chats there, and the books you add signed out are kept apart from them. Signing in shows only that account's library; signing out shows the books added signed out, and the account's come back when it signs in again. Your settings and API keys are the same for everyone on the device.</p>
<p>The first time an account signs in while there are books added signed out, HonyakuAI asks what to do with them: <strong>Merge</strong> moves them into the account, which syncs them, and <strong>Keep separate</strong> leaves them on the device for whoever is signed out. Kept separate, no account takes them until you tap <strong>Allow merging</strong> on the account card while signed out; the next sign-in is then asked again.</p>
<p>If an account whose books are on the device was deleted somewhere else, HonyakuAI asks whether to keep its books here or delete them from the device. A backup holds the library you see now, and restoring one puts it there.</p>
<p><strong>Delete database</strong> in Settings deletes only this device's copy while you are signed in: it syncs once more, signs you out and deletes the account's library from the device. The books stay in your account and on your other devices, and signing in again downloads them as on a new device. Library chats are only on the device, so the account's are deleted with its library. If that last sync doesn't go through, it warns you first, as changes that haven't reached your account would be lost. Signed out, it deletes the books added signed out.</p>

<h3>Deleting Your Account</h3>
<p><strong>Delete account</strong> in Settings' <strong>Delete &amp; Reset</strong> card deletes your anttila.dev account for good, with everything it synced, in every anttila.dev app you use it in, and ends an Anttila Sync subscription bought on anttila.dev; one bought in Google Play or the App Store goes on until you cancel it there, as the dialog says. It asks you to type your email first. The books on your device stay there, no longer synced, with the ones added signed out.</p>
