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

**Tools are methods.** Any method on `KudzuToolbox` with a `<kudzuTool:description:parameters:>` pragma is a tool. The agent adds tools by compiling such methods, in an extension protocol of one of its own packages, and they are offered to the model from its next step on.

**Kernel and growth.** `Kudzu-Core` and `Kudzu-UI` are where the agent starts, not a boundary: it may change anything, them included, and is asked to tell you when it does. What it adds goes in packages of its own, named `Kudzu-*` and organized as it sees fit; it adds each one to `BaselineOfKudzu` and to the Iceberg repository, so that you can commit them and load them into a fresh image. If it breaks itself, the Pharo browser and debugger are your way back in.

**Hot swapping.** Each step of a turn is a fresh message send, so changes to the agent's own methods take effect from the next step.

**Failures.** Requests that fail with a rate limit, overload, server or network error are retried, after the delays in `Kudzu agent retryDelays` or as long as the API asks. A reply that reaches `max_tokens` is kept, but a tool call it was cut off in is not run; the model is told so and can send it again. Any other error ends the turn and is reported with the top of its stack, so the next turn can start.

**Listeners.** The chat window and the Transcript log follow a turn through listeners (`Kudzu agent addListener:`). Each listener is called from a process of its own, so one that blocks holds up only itself. That matters because a suspended job keeps the locks it holds: a job parked inside the Transcript's critical section would otherwise stop the agent at its next log line.

**Prompt caching.** The system prompt and the end of the conversation are cache breakpoints. The cache matches requests by their prefix, so the system prompt holds nothing that changes from one request to the next (not even the time).

## Tests

Run the tests from the Test Runner in the image, or from a shell:

```sh
scripts/test.sh
```

Like the format script below, it needs `PHARO_VM` and `PHARO_IMAGE` (or Pharo installed under `/opt/pharo`) and works on a copy of the image. CI runs both scripts on every pull request and push to main.

To check a setup against the real API, `scripts/try.sh [model]` (default `claude-haiku-5-5`) has the model do three small things: a plain eval, fix-and-continue on a broken method, and growing a new tool. It prints what the agent does and the tokens each request used, and exits 1 if any of the three didn't happen. It needs `ANTHROPIC_API_KEY`, and spends a little of it.

## Formatting

The code in `src/` is formatted with Pharo's own formatter, the one behind the browser's Format command. To format it from a shell:

```sh
scripts/format.sh           # rewrite src/
scripts/format.sh --check   # exit 1 if anything is not formatted
```

The script needs a Pharo VM and a Pharo 13 image: set `PHARO_VM` and `PHARO_IMAGE`, or install them at `/opt/pharo/vm/bin/pharo` and `/opt/pharo/image/Pharo.image`. It works on a copy of the image. A method whose formatted source would not compile to the same code is left alone and reported.

## Status

The kernel loads and its tests pass on Pharo 13.1, and CI runs them on every pull request. A fix-and-continue turn runs end to end through the chat window against a scripted stand-in for the Messages API.

Not built yet, and meant to be grown by the agent rather than added to the kernel: saving the conversation outside the image, and compacting it before it outgrows the model's context window. Until then a long conversation ends in API errors, and `Kudzu reset` starts a new one.
