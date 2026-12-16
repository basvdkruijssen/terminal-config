# Third-party attribution

This repo's own code is MIT-licensed, see [`LICENSE`](./LICENSE). It also
contains material from one upstream collection, reproduced below with the
copyright and permission notice its license requires, and subscribes to a
second one without copying it.

## pstack

Source: [cursor/plugins, `pstack/` directory](https://github.com/cursor/plugins/tree/main/pstack)
Author: Lauren Tan ([@poteto](https://x.com/poteto))
License: MIT

Covered by this notice: everything under `plugins/bvdk-pstack-discipline/`,
meaning `skills/unslop`, `no-comments`, `technical-writing`, `bro`, all 23
`principle-*` skills, and `agents/comment-sicko.md`, plus the
`engineering-principles` skill that `scripts/package-desktop-skills.*` builds
from the `principle-*` skills. Nothing else from pstack is included.

### Provenance and changes

The text is pstack as it stood when first imported on 2026-09-11. Upstream has
changed most of these files since, and this repo has not been re-synced. Changes
made here:

- `unslop`: `disable-model-invocation` removed, so Claude applies it on its own.
  Its description is now "Cut AI tells from any writing. Must always apply."
- `no-comments` and `comment-sicko`: adapted to Claude Code. The agent is
  spawned through the Agent tool as `bvdk-pstack-discipline:Comment Sicko`,
  and the references to pstack's `/how`, `/why` and `/architect` skills, which
  are not ported, are replaced by tracing the symbol through its callers and git
  history, and by sketching the shape in-thread or with one Plan agent.
- `principle-prove-it-works`: the pointer to pstack's `show-me-your-work` skill,
  which is not ported, is removed.

### Not ported

- `poteto-mode`, `arena`, `swarm`, `architect`, `interrogate`, `how`, `why`,
  `recall`, `reflect`, `automate-me`, `make-bot-ui`, `teach`,
  `show-me-your-work`, `figure-it-out`, `create-verification-skill`,
  `maintain-verification-skill`, `typescript-best-practices`: these depend on
  Cursor-specific mechanics (`.cursor/rules/*.mdc`, `/add-plugin`, Cursor's
  `/loop`, Cursor model slugs like `grok-4.6-fast-xhigh` / `gpt-5.6-sol-max`, and
  Cursor's own Task/agent routing) or duplicate what Claude Code already
  provides natively (parallel subagents via the `Agent` tool, multi-stage
  orchestration via `Workflow`). Porting them would mean maintaining a second,
  competing orchestration layer.
- `setup-pstack`: writes Cursor model-routing config; meaningless outside
  Cursor.
- The standalone `tdd` skill: mattpocock's `tdd` skill already covers this
  ground and is the one installed here (see below); keeping both would give
  two skills the same job.

### License text

```text
MIT License

Copyright (c) 2026 Lauren Tan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

This is the text of `pstack/LICENSE` in cursor/plugins.

## mattpocock/skills

Source: [mattpocock/skills](https://github.com/mattpocock/skills)
Author: Matt Pocock
License: MIT

Not vendored. It is installed as a live subscription to the official Claude
Code plugin marketplace (`claude plugin install mattpocock-skills`), so nothing
from it is copied into this repo and no notice is needed here. See `README.md`
for the install step.

## microsoft/azure-skills

Source: [microsoft/azure-skills](https://github.com/microsoft/azure-skills)
Author: Microsoft
License: MIT

Not vendored. `scripts/setup.*` register the `azure-skills` marketplace and
install `azure@azure-skills` as a live subscription, so nothing from it is
copied into this repo and no notice is needed here.
