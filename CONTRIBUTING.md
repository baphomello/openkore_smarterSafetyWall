# Contributing to Smarter Safety Wall

You can help by reporting a reproducible bug, improving the documentation,
or submitting a patch. Use English for issues, pull requests, and
repository text. Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Issues

Search [existing issues](https://github.com/baphomello/openkore_smarterSafetyWall/issues)
before opening one. Use the bug report form to describe what happened
and what you expected. Include the plugin and OpenKore revisions, server
type, relevant settings, and the affected monster ID when applicable.
Share the shortest reproduction you have. Remove credentials, account
details, and private server addresses from logs and settings.

Use [Discussions](https://github.com/baphomello/openkore_smarterSafetyWall/discussions)
for help with setup and general questions. Send vulnerability reports
through the private channel in the [security policy](SECURITY.md).

## Patches

1. Fork the repository and make a focused change on a branch.
2. Follow the [project guide](AGENTS.md) for code style and verification.
   Keep wall placement and defensive movement in the plugin. OpenKore
   owns combat settings and skill selection.
3. Run `perl -S prove -I. tests`. For a behavior change, include a regression
   test when the existing suite would miss it. If you can test on an
   isolated server, include the scenario and what you observed.
4. Open a pull request describing why the change matters, which behavior
   it affects, and the checks you ran. Update the relevant guides when
   setup or behavior changes.

Contributions follow the repository's [GPLv2 license](LICENSE). Preserve
the existing copyright and license notices.
