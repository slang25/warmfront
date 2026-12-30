# warmfront

Shows what a pull request touches and how far it reaches, as heat over a map of your codebase.

<a href="https://raw.githubusercontent.com/slang25/warmfront/main/docs/example/live.svg">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/example/dark.svg">
  <img alt="A map of JustSaying in 17 named regions. Heat covers Publishing and parts of the SNS and SQS regions, with green around it" src="docs/example/light.svg" width="100%">
</picture>
</a>

<sub>[JustSaying #1335](https://github.com/justeattakeaway/JustSaying/pull/1335), which added SNS batch publishing. Click to open it full size, then a dot to open its diff, or the code itself if the dot is green.</sub>

- **Orange** is what the pull request changes, hotter with more lines.
- **Green** is unchanged code that uses it, in JavaScript, TypeScript and C#.
- **The map stays put.** Your coding agent draws it once, as named regions, and you commit it. After
  that no model is involved, and a region is always in the same place, so you learn where things are.

## Add it to your pull requests

### 1. Draw the map

Paste this to your coding agent, in your repository:

```text
Draw a warmfront map of this repository.
1. Download the warmfront release for this machine from
   https://github.com/slang25/warmfront/releases/latest and unpack it outside the repository.
2. Run `warmfront survey` in the repository and follow the brief it prints, through to `warmfront seal`.
3. Show me the regions you chose. Don't commit yet.
```

Look over the regions, then commit `.warmfront/map.json`.

### 2. Add the workflow

Save this as `.github/workflows/warmfront.yml`:

```yaml
name: warmfront
on: pull_request
permissions:
  contents: write        # to store the drawings
  pull-requests: write   # to post the comment
concurrency:
  group: warmfront-${{ github.event.pull_request.number }}
  cancel-in-progress: true
jobs:
  draw:
    runs-on: ubuntu-latest
    steps:
      - uses: slang25/warmfront@v0.2.0
```

That is all of it: no checkout and no secrets. Each pull request gets one comment, updated on every push.

### Pull requests from forks

GitHub gives these a token that can only read, so the workflow above skips them with a notice. If your
project takes pull requests from forks, replace `on: pull_request` with:

```yaml
on:
  pull_request_target:
    types: [opened, synchronize, reopened]
```

This event hands the job a token that can write, even for a stranger's pull request. warmfront is safe
to run this way because it reads the commits as data and never checks out or runs what is in them. Keep
this job to that one step: never add one that checks out or builds the pull request.

### Options

| Input | Default | |
|---|---|---|
| `map` | `.warmfront/map.json` | where the map is |
| `token` | the job's own | needs `contents` and `pull-requests` write access |
| `pull-request` | the one that started the job | the number to draw |

The drawings are stored in your repository under `refs/warmfront/pr-N`, which `git clone` and
`git fetch` leave alone. To remove one: `git push origin --delete refs/warmfront/pr-N`.

## Use it from a terminal

Binaries for Linux, macOS and Windows are on the
[releases page](https://github.com/slang25/warmfront/releases/latest). For example, on a Mac with Apple
silicon:

```sh
curl -fsSL https://github.com/slang25/warmfront/releases/latest/download/warmfront-macos-arm64.tar.gz | tar xz warmfront
```

```sh
warmfront render --base main --out drawn   # light.svg, dark.svg and live.svg
warmfront reach --base main                # the green files, as text
warmfront help                             # everything else
```

Each release also has checksums and a build attestation:
`gh attestation verify warmfront-macos-arm64.tar.gz -R slang25/warmfront`.

## How far to trust the green

It is a quick guide to a change's reach and not a compiler: expect the odd file too many or too few.
In C# it does not follow operators, indexers, Razor, generated code that is not committed, or the
`#else` side of an `#if`. Code that a change removes is not followed in any language.

## Credit

warmfront is modelled on [isobar](https://github.com/r3al1tym/isobar) by
[r3al1tym](https://github.com/r3al1tym), a Claude Code mod that draws your agent's changes in a pane as it
works. The idea is isobar's: a map an agent draws once, heat where the change landed, and green where it
reaches. warmfront is written from scratch and brings that to pull requests. If you want it live in your
terminal, use isobar.

Parsing is done by [tree-sitter](https://tree-sitter.github.io). warmfront is written in
[Blood](https://blood-lang.org).

## Develop

With Blood 0.0.25 and Clang: `blood test`, `blood build`, then `action/test.sh ./warmfront` for the
action. To release, set the version in `package.blood` and the workflow above, and push the matching tag.

[MIT](LICENSE)
