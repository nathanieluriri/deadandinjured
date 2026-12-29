# Prompts

Start a session at the root of this repository and paste the first prompt. Use the second for every session after that.

## First session

```text
You are building the Dead & Injured Flutter app in this repository.

Read these in full before writing any code:
1. CLAUDE.md
2. mobile/README.md
3. mobile/docs/01-product.md, 02-design.md, 03-architecture.md, 04-build-plan.md
4. web/README.md and web/design/studio-notes.md
5. web/src/shared/rules.js, web/src/shared/game.js, web/src/client/ai.js,
   web/src/client/net.js, web/src/client/match.js, web/src/worker/room.js
Open every image in web/design/references/ at full size before any screen design.
Run the web game locally and play one match, so you know what the app has to beat.

Then build phase 0 from mobile/docs/04-build-plan.md, and only phase 0.

How to work:
- The code in web/src/shared is the truth about the rules. The plan is the truth
  about the app. If they conflict, or the plan is wrong, tell me before going on.
- Do not break the web game. Server changes only add, and web tests must pass.
- Never touch production: no deploys, no remote database commands, no secrets.
  Give me the exact command and tell me why.
- Check each package's current docs before using it. flutter_scene changes often:
  run dart run flutter_scene:init and read the skills it installs.
- Use the packages named in the plan. Ask before adding another.
- Look at what you build: run it, take screenshots, compare them with the design.
- A phase is done when every line of its finish line has been run and seen to
  pass. Say plainly what you could not check, such as speed on a real phone.
- Keep notes and measurements in mobile/docs/build-notes.md.
- Commit small steps on a branch. Few comments in code. No em dashes. No AI
  attribution anywhere.

Before starting, tell me in a few lines: what phase 0 will produce, which
decisions in the plan you need from me now, and anything that looks wrong.
```

## Every session after that

```text
Continue the Dead & Injured Flutter app. Read CLAUDE.md, mobile/README.md, the four
documents in mobile/docs, and mobile/docs/build-notes.md. Check the state of the
code against the notes by running the tests.

Then build the next unfinished phase in mobile/docs/04-build-plan.md, and only that
phase, under the working rules in mobile/docs/PROMPT.md. Finish by running every
line of its finish line, updating build-notes.md, and telling me what passed, what
did not, and what you need from me.
```

## When a screen looks wrong

```text
This screen is not good enough: [screenshot, and what bothers you].
Compare it with mobile/docs/02-design.md and the images in web/design/references/.
Say what is wrong in terms of the five principles, propose one fix, build it, and
show me before and after at 390 x 844 and 320 x 568.
```
