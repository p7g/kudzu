# kudzu

A self-modifying agent that lives in a Pharo image and grows by changing it.

The kernel is small: an agent loop that talks to a model (through the Anthropic Messages API, or any API that follows Open Responses), a toolbox, and a job runner whose jobs park on errors instead of unwinding. Everything else (integrations, a web UI, schedules, new workflows) is meant to be grown by the agent itself, inside the running image.

## Loading

Pharo 14. Clone this repository, then in a Playground:

```smalltalk
Metacello new
	baseline: 'Kudzu';
	repository: 'gitlocal:///path/to/kudzu/src';
	load.
```

Or add the clone in Iceberg (Add, then Import from existing clone) and install the baseline from its context menu, which also lets you commit what the agent grows.

Start Pharo with `ANTHROPIC_API_KEY` set, or set the key in the image. The key belongs to the client, which the Claude models share, so it is set once:

```smalltalk
KudzuAnthropicClient default apiKey: 'sk-ant-...'.
```

### Models

An agent talks to a model, a `KudzuModel`. A model holds what is particular to it: the name the API knows it by, the token limit and, for Open Responses models, the reasoning effort. It also holds the client of its API, which holds the API key and where requests go. Each agent has a model of its own, so you can have conversations on models of different cost or from different providers at once.

```smalltalk
KudzuClaudeModel opus.      "the default, KudzuModel default"
KudzuClaudeModel sonnet.
KudzuClaudeModel haiku.
KudzuOpenResponsesModel deepseekPro.
```

Each preset answers a new model on the shared client of its provider, so changing one agent's model (`agent model maxTokens: 4000`) affects no other agent.

`KudzuResponsesClient` talks to any API that follows Open Responses, the open specification of OpenAI's Responses API. For DeepSeek, start Pharo with `DEEPSEEK_API_KEY` set. For another provider, make a client with its base URL and the environment variable that holds its key, and a model on it:

```smalltalk
KudzuOpenResponsesModel
	named: '...'
	client: (KudzuResponsesClient new
		baseUrl: 'https://api.openai.com/v1';
		apiKeyVariable: 'OPENAI_API_KEY';
		yourself).
```

A conversation can't move from one API to another, and its system prompt and tools depend on the API, so an agent keeps the model it started with.

## Using it

There is no global agent: each of these makes a new one, on the default model or on the model you give.

```smalltalk
Kudzu open.                              "chat window"
Kudzu openWith: KudzuClaudeModel haiku.  "the same, on another model"
Kudzu ask: 'Hello'.                      "from a Playground; output goes to the Transcript; answers the agent"
Kudzu ask: 'Hello' model: aModel.
```

An agent understands `stop` (interrupt the current turn) and `reset` (forget the conversation and terminate all jobs), and its window has a Stop button.

A turn runs in its own process, so the image stays usable while the agent works. The image is not saved automatically.

## How it works

**Jobs.** The `eval` tool runs code as a `KudzuJob` in a separate, lower-priority process. When the code signals an error, the job's handler suspends the process on top of the signaling stack instead of unwinding, so every frame stays live. A job that runs past its timeout is suspended wherever it is.

**Debugging tools.** On a suspended job the agent can use `stack`, `frame` (receiver, instance variables, temporaries, source with the current expression marked), `eval_in_frame`, `restart_frame` (rerun a frame with the newest version of its method: the usual fix-and-continue), `return_from_frame`, `proceed`, `retry` and `terminate`.

**Tools are methods.** Any method on `KudzuToolbox` with a `<kudzuTool:description:parameters:>` pragma is a tool. The agent adds tools by compiling such methods, in an extension protocol of one of its own packages, and they are offered to the model from its next step on.

**One prompt and tool list per conversation.** The model's thinking blocks are bound to the system prompt and the tools list: send one back after either has changed and the API rejects the request. So the agent reads its system prompt once per conversation and only ever adds to the tools list:

- A tool grown during a conversation is added at the end of the list as a deferred tool. The model doesn't see it until it finds it with tool search (`tool_search_tool_bm25`), which is in the list from the start.
- A tool whose name, description or parameters change keeps its first definition in the list; the new one is sent in a system message appended to the conversation (beta `inline-tools-2026-09-15`). Changing only a tool's code changes nothing the API sees.
- At the start of a conversation, `Kudzu-Core`'s tools are always loaded. The tools the agent has grown are loaded too while there are at most an agent's `loadedToolLimit` of them (10), and deferred otherwise.
- A change to `KudzuAgent>>systemPrompt` takes effect in the next conversation. `KudzuAgent>>reset` starts one.

**Other APIs.** The agent keeps its conversation in the shape of the Messages API. `KudzuResponsesClient` translates it to Open Responses input items for each request, and translates the response back. Some parts have no counterpart there:

- There is no tool search, so no tool is deferred. A tool grown during a conversation is added to the end of the tools list, and the model is told about it in a message.
- A tool whose definition changes is redefined in the tools list itself, and the model is told so in a message where the Messages API would have had the new definition.
- Reasoning comes back with its encrypted content and is kept in the conversation as it came, so nothing is stored on the provider's side (`store: false`).
- Providers cache prompts by prefix on their own, without breakpoints.

**Kernel and growth.** `Kudzu-Core` and `Kudzu-UI` are where the agent starts, not a boundary: it may change anything, them included, and is asked to tell you when it does. What it adds goes in packages of its own, named `Kudzu-*` and organized as it sees fit; it adds each one to `BaselineOfKudzu` and to the Iceberg repository, so that you can commit them and load them into a fresh image. If it breaks itself, the Pharo browser and debugger are your way back in.

**Hot swapping.** Each step of a turn is a fresh message send, so changes to the agent's own methods take effect from the next step.

**Failures.** Requests that fail with a rate limit, overload, server or network error are retried, after the delays in an agent's `retryDelays` or as long as the API asks. A reply that reaches `max_tokens` is kept, but a tool call it was cut off in is not run; the model is told so and can send it again. Any other error ends the turn and is reported with the top of its stack, so the next turn can start.

**Listeners.** The chat window and the Transcript log follow a turn through listeners (`KudzuAgent>>addListener:`). Each listener is called from a process of its own, so one that blocks holds up only itself. That matters because a suspended job keeps the locks it holds: a job parked inside the Transcript's critical section would otherwise stop the agent at its next log line.

**Prompt caching.** The system prompt and the end of the conversation are cache breakpoints. The cache matches requests by their prefix, which the rules above keep intact. The first deferred tool added to a conversation costs one cache miss; later ones don't. The system prompt holds nothing that changes between conversations for no reason (not even the time), so each new conversation can reuse it from the cache.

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

The script needs a Pharo VM and a Pharo 14 image: set `PHARO_VM` and `PHARO_IMAGE`, or install them at `/opt/pharo/vm/bin/pharo` and `/opt/pharo/image/Pharo.image`. It works on a copy of the image. A method whose formatted source would not compile to the same code is left alone and reported.

## Status

The kernel loads and its tests pass on Pharo 14, and CI runs them on every pull request. A fix-and-continue turn runs end to end through the chat window against a scripted stand-in for the Messages API. Against DeepSeek (`deepseek-v4-pro`, through `KudzuResponsesClient`), real turns evaluate code, fix a broken method and restart its frame, and grow a new tool and call it.

Not built yet, and meant to be grown by the agent rather than added to the kernel: saving the conversation outside the image, and compacting it before it outgrows the model's context window. Until then a long conversation ends in API errors, and an agent's `reset` starts a new one.
