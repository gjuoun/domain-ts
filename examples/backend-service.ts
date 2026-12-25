// Template example: a backend project (REST gateway + CLI + worker).
// Copy this file and rename the fields — nothing here is forced by the SDK.
// The PROFILE lines are the whole contract: gates validate and drift-check
// whatever fields the repo declares, and ignore everything else.
import { makeDsl, type Profile } from "../src/dsl.ts";

// The fields type is the single declaration: the status union lives here,
// no separate STATUSES constant. PROFILE only adds runtime drift policy
// (which the type cannot express); the CLI picks up that export and derives
// the status vocabulary from the map itself.
export interface BackendFields {
	readonly status: "live" | "wip";
	readonly entry: string;
	readonly cmd?: string;
	readonly config?: readonly string[];
	readonly queue?: string;
}

export const PROFILE: Profile = {
	entry: { kind: "file", drift: "exists", required: true },
	cmd: { kind: "text" },
	config: { kind: "symbol", drift: "rg" },
	queue: { kind: "text" },
};

const { area, feature, defineMap } = makeDsl<BackendFields>();

export const map = defineMap({
	gateway: area("Gateway", {
		"http-api": feature({
			status: "live",
			kind: "rest",
			does: "accepts jobs over HTTP, validates the payload, enqueues them",
			entry: "src/http.ts",
			api: { method: "POST", path: "/v1/jobs" },
			config: ["MAX_CONCURRENCY"],
			verify: ["test/http.test.ts"],
			expect: "a malformed payload is rejected with 400 and nothing is enqueued",
		}),
		"serve-cmd": feature({
			status: "live",
			kind: "cli",
			does: "starts the gateway: binds the port, loads config, enqueues to the worker",
			entry: "src/cli.ts",
			cmd: "serve",
			dependsOn: ["gateway-http-api"],
			expect: "serve binds the configured port within a second and answers GET /health",
		}),
	}),
	worker: area("Worker", {
		"job-queue": feature({
			status: "wip",
			kind: "queue",
			does: "runs enqueued jobs one at a time and records the outcome",
			entry: "src/worker.ts",
			queue: "jobs",
			dependsOn: ["gateway-http-api"],
			expect: "a failed job records its error and the next job still runs",
			gaps: ["retry policy is not decided yet"],
		}),
	}),
});
