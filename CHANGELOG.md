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
- **Max Batch Size**: A slider in Settings for about how much translation one batch asks for, 1k to 6k tokens, counted from the text the model is sent rather than the book's formatting. Untranslated chapters, and a chapter you translate again, are split again when it changes, and a web novel chapter too long for one batch is split into parts. The estimate above the Translate button and the run's percentage are counted the same way, and a finished run shows how many of the tokens received went to thinking and how many to writing.
- **Checked Batches**: Every batch is checked for missing pages, cut-off answers, untranslated text, lost paragraphs, length and glossary use, and retried automatically, with a clear reason when one still fails.
- **Library and Series**: Series with their own glossaries and books, a page per book with its synopsis and chapters (the title, synopsis and tags are translated together with the chapter titles: the first ten from the book page, all of them by a run), Continue reading, and a queue that translates books one after another; a queued book's page says how many books go before it, or why its run failed. The card at the top of the library shows the book you read last; opening other books, or their reader, to check something doesn't replace it.
- **Web Novel Import**: Narou, Nocturne, Moonlight, Midnight and Kakuyomu, a few chapters now and more later, and a Find a novel chat to search for books or ask about ones in your library.
- **Review and Edit**: A Review tab that steps through flagged passages, hand edits with undo, translating flagged passages again, and an assistant whose edits you approve.
- **Glossary**: Edit it, import and export it as YAML, and take the AI's suggestions.
- **Reader**: A full-screen paged reader with themes, and side-by-side views on wide windows. A break between scenes shows as a wider gap.
- **EPUB Export, Backup and Sync**: Export a translated EPUB, back up all app data, and sync between your devices end-to-end encrypted with an Anttila.dev account and an Anttila Sync subscription (€9 a year for every anttila.dev app, the first 7 days free). Delete account in Settings' Delete & Reset card deletes the account and everything it synced. If a later release changes what syncs in a way this version can't follow, sync pauses and Settings asks you to update; changes made meanwhile stay on this device.
- **Deleted Books Come Back When Worked On Elsewhere**: A book deleted on one device comes back on every device, with everything in it, if another device translated, edited or read it after the deletion, or imported it again. Work from before the deletion goes with it. The cloud keeps no deleted books; the device that still has one sends it again, and a device that had unsent work in a deleted book no longer fails to sync.
- **Each Account Has Its Own Library**: Every anttila.dev account that signs in on a device keeps its own books, series and glossaries there, so two people sharing a computer each see only theirs, and the books added signed out show while nobody is signed in. The first sign-in asks whether to merge the books added signed out into the account or keep them separate; deleting an account keeps its books on the device. Signing out or switching accounts first stops a translation run or web novel import, keeping the batches and chapters it finished, and syncs them before the account's library closes. Signed in, Reset database data deletes only this device's copy: it syncs once more (warning you if that fails), signs you out and deletes the account's library here, so signing in again downloads it as on a new device.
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
- **Space Below Chat Messages**: Scrolling up in a chat no longer takes away the space under your last message.
