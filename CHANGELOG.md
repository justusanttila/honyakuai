# Changelog

All notable changes to HonyakuAI are listed here, newest first. The Release
workflow in the Anttila.dev releases repository takes the section of the
version it publishes as the release notes on GitHub and in the in-app update
check.

---

## [1.0.0] — December 2026

### What's New
- **Translate Whole Books With AI**: Choose from several AI providers, or any OpenAI-compatible server, and translate a book in batches that share one conversation, so names and style stay consistent and the provider's prompt cache keeps it affordable.
- **Any Source Language**: The book's language is detected when you import it, and you pick one translation language in Settings.
- **Max Batch Size**: A slider in Settings for about how much translation one batch asks for, 1k to 6k tokens, counted from the text the model is sent rather than the book's formatting. Batches are made when a translation starts, so a new size counts from the next run, and a chapter too long for one is cut between scenes when it can be. The estimate above the Translate button and the run's percentage are counted the same way, the progress bar moves while the AI thinks and as each batch streams in, and a finished run shows how many of the tokens received went to thinking and how many to writing.
- **Checked Paragraph by Paragraph**: Every answer is checked for missing pages, cut-off answers, untranslated text, lost paragraphs, length and glossary use. The paragraphs that are fine are saved, only the rest is asked for again, and a chapter that still fails says why. A chapter translated again keeps its old text wherever the new one fails.
- **Library and Series**: Series with their own glossaries and books, a page per book with its synopsis and chapters (the title, synopsis and tags are translated together with the chapter titles: the first ten from the book page, all of them by a run; its progress shows on the page, in the library and in the bar at the bottom), Continue reading, and a queue that translates books one after another; a queued book's page says how many books go before it, or why its run failed. The card at the top of the library shows the book you read last; opening other books, or their reader, to check something doesn't replace it.
- **Web Novel Import**: Narou, Nocturne, Moonlight, Midnight and Kakuyomu, a few chapters now and more later (loading the next ones reads only the part of the contents they are on), and a Find a novel chat to search for books or ask about ones in your library.
<<<<<<< Updated upstream
- **Review and Edit**: A Review tab, chapter by chapter, that steps through flagged passages, hand edits with undo that also works after a restart, translating flagged passages again, and an assistant whose edits you approve.
- **Translations One Paragraph Off**: When the AI skipped or split a paragraph, Move translations in Review shifts everything after it up or down in one step, with one undo. The assistant can do it too.
- **Readings From the Original**: Readings printed over words (furigana) are kept from the import on. The AI uses them for names and wordplay, the glossary fills in how a name is read, and a book read in Japanese shows them. Books you already have get them too.
- **Glossary**: Entries have a reading and a character's gender, which a run fills in when the text shows them. Edit it, import and export it as YAML, and take the AI's suggestions.
=======
- **Review and Edit**: A Review tab that steps through flagged passages, hand edits with undo, translating flagged passages again, and an assistant whose edits you approve.
- **The Keyboard Stays Up While You Edit**: Tapping another place in a paragraph you are editing moves the cursor there without the keyboard going away and coming back. With a hardware keyboard, J and K type letters in the edit box instead of jumping to the next or previous note.
- **Glossary**: Edit it, import and export it as YAML, and take the AI's suggestions.
>>>>>>> Stashed changes
- **Built-In Honorifics**: Aniki, aneki and more spellings of onii-chan and onee-chan are in the built-in glossary, and a line where the AI left one out gets a note in Review. Your own entry for the same term goes before the built-in one.
- **Fewer False Glossary Notes**: A family name on its own no longer gets a note for every relative in the glossary, and the AI adds the family name as an entry of its own. A kanji name inside a verb, such as 歩 in 歩く, isn't taken for the name, and a term of one kanji or only hiragana, such as 光 or さくら, is checked only where the text makes clear it is a person, as in 光さん.
- **Translating Again Starts Fresh**: A chapter you reset or translate again is translated without the AI seeing its old translation. HTML tags such as `<p>` and text repeated from the batch before no longer end up on the page.
- **Books Are Stored by Paragraph**: Books are kept as paragraphs instead of batches, and the ones you have are moved over when the app starts. Marks such as `p>` that older versions left in the original of web novels are cleaned away, warnings on translated books are checked again by today's rules, and an edit syncs only its paragraph. Every device needs this version to go on syncing.
- **An Assistant That Knows Its Own Work**: The assistant and Explain speak of the translation as their own, and an edit to a line of dialogue keeps its quotation marks.
- **Reader**: A full-screen paged reader with themes, and side-by-side views on wide windows. A break between scenes shows as a wider gap.
- **EPUB Export, Backup and Sync**: Export a translated EPUB, back up all app data, and sync between your devices end-to-end encrypted with an Anttila.dev account and an Anttila Sync subscription (€9 a year for every anttila.dev app, the first 7 days free). Delete account in Settings' Delete & Reset card deletes the account and everything it synced. If a later release changes what syncs in a way this version can't follow, sync pauses and Settings asks you to update; changes made meanwhile stay on this device.
- **Deleted Books Come Back When Worked On Elsewhere**: A book deleted on one device comes back on every device, with everything in it, if another device translated, edited or read it after the deletion, or imported it again. Work from before the deletion goes with it. The cloud keeps no deleted books; the device that still has one sends it again, and a device that had unsent work in a deleted book no longer fails to sync.
- **The Same Book on Two Devices**: A book imported on two devices before they synced comes together as one: the translated titles and text win over the untranslated copy, and the second series made for it isn't left behind empty. A book whose series was deleted on another device gets a series of its own again.
- **Reset Part of the Metadata**: Book Metadata can be reset as soon as anything in it is translated, also while chapter titles are still untranslated. It clears the translated title, author, synopsis, tags and chapter titles.
- **Each Account Has Its Own Library**: Every anttila.dev account that signs in on a device keeps its own books, series and glossaries there, so two people sharing a computer each see only theirs, and the books added signed out show while nobody is signed in. The first sign-in asks whether to merge the books added signed out into the account or keep them separate; deleting an account keeps its books on the device. Signing out or switching accounts first stops a translation run or web novel import, keeping what it finished, and syncs them before the account's library closes. Signed in, Reset database data deletes only this device's copy: it syncs once more (warning you if that fails), signs you out and deletes the account's library here, so signing in again downloads it as on a new device.
- **Signing In Opens the Account's Library at Once**: After signing in, the account card could say the library syncs with another account until the app was restarted. Your devices lists only the devices where you use HonyakuAI, not those of other anttila.dev apps.
- **On Mac, iPhone and iPad**: HonyakuAI now runs on macOS, with an installer that replaces the copy in Applications, and on iPhone and iPad. On iPhone and iPad, keep the app open while a book translates: iOS pauses it in the background.
- **Runs in the Background on Android**: Translations, imports and Translate book details keep going with the screen off, and a notification says when they finish.
- **Updates From the App**: HonyakuAI checks for a new version, downloads it and starts the installer for you. Installed from Google Play, the Microsoft Store, Flathub or the Snap Store, it gets its updates there instead: Google Play's own update screen, or a line in Settings naming the store that keeps it up to date.
- **Cloud Space**: The account card warns at 80% of your space, stops syncing pictures at 90% while text keeps syncing, and offers Add 5 GB (€5 a year, or the store's price in Google Play). When a plan ends, it says how long your books stay in the cloud: a year.
- **Anttila Sync in Google Play**: HonyakuAI from Google Play sells Anttila Sync there, at the store's price, with Restore purchases and Manage in Google Play. From the Microsoft Store, Flathub or the Snap Store, it is bought on anttila.dev as before. Deleting the account says when a subscription from a store has to be cancelled there.
- **Settings in Two Tabs**: **AI** holds the provider, model, translation options and context; **App & Data** holds the appearance, the account, Backup & Restore, and a **Delete & Reset** card with Delete database, Reset settings and Delete account. Check for updates is in the About dialog.
- **Sampling**: A Sampling page, from Translation Options, with the temperature and Top P, Top K, Min P and the repetition, frequency and presence penalties, showing only what the chosen provider takes. A setting left off isn't sent, so the provider uses its own default.

### Fixed
- **Swiping Between Chapters**: Swipes back and forth over a chapter's end all count, also before the page has settled, and a swipe settles as fast as a tap turns the page.
- **Sepia and Selected Text**: Sepia is clearly warmer than Light, and selected text shows in every reader theme.
- **Last Read**: Only turning pages marks a book as read; opening one to look at it leaves the Library's order alone.
- **Review From the Reader**: Every paragraph you selected is marked, in a stronger colour.
- **Split Joined Lines**: A joined paragraph can be taken apart again in Review.
- **Apply After Asking**: A change you asked the assistant about can still be applied from its card.
- **Follow-Up Questions in Explain**: Your question moves to the top with its answer below it, instead of hiding under the screen.
- **Translating a Web Novel From Another Device**: Translate keeps working after the novel's Japanese was downloaded while the book was open, instead of saying the file format is unsupported until you open the book again.
- **Space Below Chat Messages**: Scrolling up in a chat no longer takes away the space under your last message.
