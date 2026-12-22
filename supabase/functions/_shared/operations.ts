import { api, reply } from "./firebase.ts";
export type Sample = { input?: number; output?: number };
export function service(action: string, kind: string) {
  if (action === "mentor" && ["lesson", "review", "chat"].includes(kind)) {
    return "AI generation";
  }
  if (action === "video") return "Video access";
  if (["checkout", "verifyPayment", "syncPayment"].includes(action)) {
    return "Payments";
  }
  if (
    ["mySupport", "flagPost", "support", "network", "thread", "followUp"]
      .includes(action)
  ) return "Support";
  return "Learning";
}
// Coalesce only identical response classes within a worker and minute.
// Each batch has one lifetime promise, so response handling never waits for Postgres.
type Metric = {
  service: string;
  ms: number;
  status: number;
  input: number;
  output: number;
};
type Batch = {
  metric: Metric;
  count: number;
  total: number;
  done: Promise<void>;
};
const batches = new Map<string, Batch>();
function record(item: Metric) {
  const key = item.service + ":" + item.status + ":" +
    Math.floor(Date.now() / 60000);
  const group = batches.get(key);
  if (group) {
    group.count++;
    group.total += item.ms;
    group.metric.ms = Math.max(group.metric.ms, item.ms);
    group.metric.input += item.input;
    group.metric.output += item.output;
    if (group.count === 100) batches.delete(key);
    return group.done;
  }
  const batch: Batch = {
    metric: item,
    count: 1,
    total: item.ms,
    done: Promise.resolve(),
  };
  batches.set(key, batch);
  batch.done = (async () => {
    await new Promise((resolve) => setTimeout(resolve, 25));
    if (batches.get(key) === batch) batches.delete(key);
    const metric = batch.count === 1
      ? item
      : { ...batch.metric, count: batch.count, totalMs: batch.total };
    try {
      await api("/rest/v1/rpc/ops_record", "POST", { metric });
    } catch {
      console.warn("ops_record failed");
    }
  })();
  return batch.done;
}
export async function observe(
  label: string,
  start: number,
  run: (sample: Sample) => Promise<Response>,
) {
  const sample: Sample = {};
  let response: Response;
  try {
    response = await run(sample);
  } catch {
    response = reply(503);
  }
  const runtime = (globalThis as unknown as {
    EdgeRuntime?: { waitUntil: (p: Promise<unknown>) => void };
  }).EdgeRuntime;
  if (runtime) {
    const metric = {
      service: label,
      ms: Math.round(performance.now() - start),
      status: response.status,
      input: sample.input ?? 0,
      output: sample.output ?? 0,
    };
    try {
      runtime.waitUntil(record(metric));
    } catch {
      console.warn("ops scheduling failed");
    }
  }
  return response;
}
