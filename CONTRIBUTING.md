# Contributing

Bug reports and small, focused pull requests are welcome. For a larger change, open an issue first so we can agree on it.

- Build and test steps are in the [README](README.md#build-and-test). No Apple developer account is needed to run the tests.
- Run the tests for what you changed and say what you ran in the pull request.
- Keep the rules in [AGENTS.md](AGENTS.md). They apply to people too: the realtime audio rules, no logging of keys or audio, theme colours, no new packages, and fixed identifiers and wire format.
- For screen changes, follow the [design system](docs/DESIGN_SYSTEM.md) and attach screenshots.
- To run on a real iPhone, change `DEVELOPMENT_TEAM` and the bundle IDs in `iOS/project.yml`, and leave that out of your pull request.

Security problems go through [SECURITY.md](SECURITY.md), not public issues.

Contributions are accepted under the [MIT licence](LICENSE).
