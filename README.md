# kudzu

A self-modifying agent that lives in a Pharo image and grows by changing it.

The kernel is small: an agent loop that talks to the Anthropic Messages API, a toolbox, and a job runner whose jobs park on errors instead of unwinding. Everything else (integrations, a web UI, schedules, new workflows) is meant to be grown by the agent itself, inside the running image.

## Loading

Pharo 13 or 14. Clone this repository, then in a Playground:

```smalltalk
Metacello new
	baseline: 'Kudzu';
	repository: 'gitlocal:///path/to/kudzu/src';
	load.
```

Or add the clone in Iceberg (Add, then Import from existing clone) and install the baseline from its context menu, which also lets you commit what the agent grows.

Start Pharo with `ANTHROPIC_API_KEY` set, or set the key in the image:

```smalltalk
Kudzu agent client apiKey: 'sk-ant-...'.
Kudzu agent client model: 'claude-opus-5-5'.   "the default"
```

## Using it

```smalltalk
Kudzu open.              "chat window"
Kudzu ask: 'Hello'.      "from a Playground; output goes to the Transcript"
Kudzu stop.              "interrupt the current turn"
Kudzu reset.             "forget the conversation and terminate all jobs"
```

A turn runs in its own process, so the image stays usable while the agent works. The image is not saved automatically.

## How it works

**Jobs.** The `eval` tool runs code as a `KudzuJob` in a separate, lower-priority process. When the code signals an error, the job's handler suspends the process on top of the signaling stack instead of unwinding, so every frame stays live. A job that runs past its timeout is suspended wherever it is.

**Debugging tools.** On a suspended job the agent can use `stack`, `frame` (receiver, instance variables, temporaries, source with the current expression marked), `eval_in_frame`, `restart_frame` (rerun a frame with the newest version of its method: the usual fix-and-continue), `return_from_frame`, `proceed`, `retry` and `terminate`.

**Tools are methods.** Any method on `KudzuToolbox` with a `<kudzuTool:description:parameters:>` pragma is a tool. The agent adds tools by compiling such methods in the `*Kudzu-Growth` protocol, and they are offered to the model from its next step on.

**Kernel and growth.** `Kudzu-Core` and `Kudzu-UI` are the kernel; the system prompt asks the agent to leave them alone unless you say otherwise. What it adds goes in `Kudzu-Growth`. If it breaks itself anyway, the Pharo browser and debugger are your way back in.

**Hot swapping.** Each step of a turn is a fresh message send, so changes to the agent's own methods take effect from the next step.

## Tests

Run the tests from the Test Runner in the image, or from a shell:

```sh
scripts/test.sh
```

Like the format script below, it needs `PHARO_VM` and `PHARO_IMAGE` (or Pharo installed under `/opt/pharo`) and works on a copy of the image. CI runs both scripts on every pull request and push to main.

## Formatting

The code in `src/` is formatted with Pharo's own formatter, the one behind the browser's Format command. To format it from a shell:

```sh
scripts/format.sh           # rewrite src/
scripts/format.sh --check   # exit 1 if anything is not formatted
```

The script needs a Pharo VM and a Pharo 13 image: set `PHARO_VM` and `PHARO_IMAGE`, or install them at `/opt/pharo/vm/bin/pharo` and `/opt/pharo/image/Pharo.image`. It works on a copy of the image. A method whose formatted source would not compile to the same code is left alone and reported.

## Status

This first version was written without a Pharo image to run it in, so expect to fix a few things on first load. The parts most likely to need adjusting are the ones that lean on Pharo internals:

- `KudzuJob>>restartFrameAt:` and `returnFromFrameAt:value:` (`Process>>popTo:`, `restartTopWith:`, `return:value:`)
- `KudzuJob>>isCompileError:` (which exception classes the compiler signals in your Pharo version)
- `KudzuJob>>markedSourceOf:` and `printTemporariesOf:on:` (`Context>>sourceNodeExecuted`, `tempNames`)
- `KudzuChatPresenter` (Spec 2 API)

`KudzuJobTest` covers the job machinery, so running it is the quickest way to find out what needs fixing. Or let the agent fix itself: that is the point.
