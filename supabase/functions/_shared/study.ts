import { api } from "./firebase.ts";
export const tools = (member_id: string, cmd: object) =>
  api("/rest/v1/rpc/study_tools", "POST", { member_id, cmd });
export async function suspension(id: string) {
  return (await tools(id, { action: "status" })).until;
}
