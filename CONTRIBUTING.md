# Contributing to Honyaku AI

Thanks for helping. This is a small project run by one developer, so a
focused change with a clear reason is the easiest to take in.

## Before you start

Bugs and ideas for the apps go to the issue forms in
[anttila.dev-releases](https://github.com/justusanttila/anttila.dev-releases/issues/new/choose), one per app. For anything bigger
than a small fix, open an issue first so we can agree on the approach
before you spend time on it.

## Building

Honyaku AI needs these packages checked out beside it, in `../packages/`:
`multi_provider_ai`, `conversation_ui`, `drift_row_sync`, `encrypted_sync`
and `anttila_updater`. [technical_architecture.md](technical_architecture.md)
describes how it is built.

```sh
flutter pub get
flutter run
```

## Checks

```sh
dart format <the files you changed>
flutter analyze
flutter test -j $(nproc)
```

After changing Drift tables or generated models, run
`dart run build_runner build`.

## The user guide

The guide on anttila.dev is kept here, in `docs/guide/`: one Markdown file
a section, with `title`, `category`, `icon` and `order` in its front
matter and HTML in its body. Change it in the same pull request as the
feature. The Release workflow in
[anttila.dev-releases](https://github.com/justusanttila/anttila.dev-releases)
copies it to the site with each release, so the site shows the guide of
the version that is out.

## Writing the change

- Match the surrounding code. Comments are plain prose about what happens
  and why, not a restatement of the code.
- A behaviour fix comes with a test that fails without it.
- Keep a pull request to one topic. The commit subject says the visible
  change; the body says the cause.
- Pull requests run CI (format, analyze, tests).

## License

By contributing you agree that your contribution is licensed under this
repository's license, FSL-1.1-ALv2 ([LICENSE.md](LICENSE.md)). Please sign off your commits
(`git commit -s`) to certify the
[Developer Certificate of Origin](https://developercertificate.org/).

## Security

Please don't report security problems in public issues; see
[SECURITY.md](SECURITY.md).
