/// Which version of [honyakuEula] the user agreed to is kept on the device;
/// raising this asks everyone to agree again.
const honyakuEulaVersion = 3;

/// End-User License Agreement text, shown on first launch and under
/// Settings › About.
const String honyakuEula = '''
END-USER LICENSE AGREEMENT (EULA) FOR HONYAKU AI

Last updated: December 2026

BY INSTALLING, COPYING, OR OTHERWISE USING HONYAKU AI, YOU AGREE TO THE TERMS OF THIS AGREEMENT. IF YOU DO NOT AGREE, DO NOT INSTALL OR USE THE APPLICATION.

1. AGE
You must be 16 or older to use Honyaku AI.

2. LICENSE GRANT
The developer grants you a limited, non-exclusive, non-transferable, revocable license to install and use Honyaku AI on devices you own or control, subject to the terms of this agreement.

Honyaku AI's source code is also offered under the license in LICENSE.md, which you can read in the app under Settings, About, Licenses. Where this agreement and LICENSE.md differ on your rights to use, copy, modify, or share Honyaku AI, LICENSE.md applies.

3. DATA PRIVACY
Honyaku AI shows no ads and has no analytics. Your books, translations, glossaries, settings, and API keys are stored on your device. The full privacy policy is at https://anttila.dev/privacy.

AI providers: when you translate or use the assistant, the text being translated and the context it needs are sent directly from your device to the AI provider you chose (such as OpenAI, Anthropic, Google, etc.). Honyaku AI does not act as an intermediary and has no access to those communications. Please review your AI provider's privacy policy for how they handle data.

Reading aloud: with a voice on your device, the text is read on the device and isn't sent anywhere; the voices are downloaded once, from Hugging Face. If you choose a voice from a service instead (OpenRouter or Venice), the text being read is sent directly from your device to that service, also when another provider translates your books, and the service charges you for it. Its own privacy policy applies.

Speaking (where the app offers it): with the speech model on your device, what you say is turned into text there and isn't sent anywhere; the model is downloaded once, from Hugging Face. If you choose a service instead (OpenRouter or Venice), the recording is sent directly from your device to that service, also when another provider translates your books, and the service charges you for it. Its own privacy policy applies.

Account and sync (optional): Honyaku AI works without an account. If you sign in to an anttila.dev account, the account service stores your email address, the devices signed in to the account (their platform, a device name, and the app version), and, if you subscribe, the state of your sync subscription. Your books and translations are encrypted on your device before they are uploaded, including their titles and pictures, and the encryption keys never leave your devices unencrypted, so the developer cannot read your synced content. The service can see when and how much your devices sync.

Deleting your account: you can delete your anttila.dev account at any time at https://anttila.dev/account, or in any anttila.dev app that offers it. This permanently deletes the account and everything it synced, in every anttila.dev app you use it with, and ends your sync subscription. The books on your device stay there.

Reports (optional): if you report AI output or a problem from the app, what you type or paste in the report is sent to the developer, together with the reason you pick, the app and its version, your platform, and for AI output the provider and model in use. Nothing else from your books is sent. Reports are kept for 90 days.

Payments: the sync subscription is sold through Polar (polar.sh), which processes the payment as the merchant of record. The developer receives the subscription's status, not your card details.

Updates: when Honyaku AI checks for updates, it downloads a version list from anttila.dev. No information about you or your content is sent with that request. anttila.dev counts how many checks it receives each day and from how many different addresses, without keeping the addresses.

4. BOOKS AND TRANSLATIONS
Importing a book or translating it with Honyaku AI does not give you any rights to it. You are responsible for having the right to use the books you import, and for respecting the rights of their authors and publishers. Do not publish or share translations of works you have no permission to translate.

Your own content, including your glossaries, notes, and edits, is your property. Honyaku AI claims no ownership, rights, or interest in it.

5. AI-GENERATED OUTPUT
Honyaku AI uses third-party AI services to translate. The developer does not control, endorse, or guarantee the accuracy, quality, or appropriateness of AI-generated output. Translations may contain errors, omissions, or unintended content. You are responsible for reviewing them before you rely on them. You agree not to use Honyaku AI to generate content that is illegal, harmful, defamatory, or infringes upon the rights of others.

6. DISCLAIMER OF WARRANTIES
HONYAKU AI IS PROVIDED "AS IS" WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, AND NONINFRINGEMENT, TO THE EXTENT THE LAW ALLOWS. THE DEVELOPER DOES NOT WARRANT THAT THE APPLICATION WILL BE ERROR-FREE, UNINTERRUPTED, OR FREE OF HARMFUL COMPONENTS.

7. LIMITATION OF LIABILITY
TO THE EXTENT THE LAW ALLOWS, THE DEVELOPER SHALL NOT BE LIABLE FOR ANY INDIRECT, INCIDENTAL, SPECIAL, CONSEQUENTIAL, OR PUNITIVE DAMAGES, OR ANY LOSS OF DATA, PROFITS, OR REVENUE, ARISING OUT OF OR IN CONNECTION WITH YOUR USE OF HONYAKU AI.

8. THIRD-PARTY SERVICES
Honyaku AI integrates with third-party AI providers and book sources, and its optional sync uses an account service hosted on Supabase and payments through Polar. Your use of these services is subject to their respective terms of service and privacy policies. The developer is not responsible for the availability, performance, or policies of third-party services.

9. UPDATES AND CHANGES
The developer may release updates to Honyaku AI that modify features, fix issues, or change functionality. This agreement may be updated from time to time; the latest version is always available within the application. When its terms change in a way that affects you, the application asks you to agree to the new version before you continue using it.

10. TERMINATION
This license is effective until terminated. It terminates automatically if you fail to comply with any term of this agreement. Upon termination, you must uninstall Honyaku AI and delete all copies.

11. GOVERNING LAW
This agreement is governed by the laws of Finland. If you are a consumer, you also keep the protection of the mandatory laws of the country you live in.

12. CONTACT
Honyaku AI is made by Justus Anttila ("the developer"), Finland. Questions about Honyaku AI or this agreement can be sent to support@anttila.dev.

By using Honyaku AI, you acknowledge that you have read, understood, and agree to be bound by this End-User License Agreement.
''';
