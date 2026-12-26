/** Stands in for "cloudflare:test": looks into the objects of our own server. */
import { host } from "./workers";

interface Named {
  space: string;
  objectName: string;
}

export const runInDurableObject = (stub: any, work: (object: any, state: any) => any) => {
  const { space, objectName } = stub as Named;
  return host.run(space, objectName, work);
};
export const runDurableObjectAlarm = ({ space, objectName }: any) => host.ring(space, objectName);
export const evictDurableObject = async ({ space, objectName }: any, options?: { webSockets?: "close" }) =>
  options?.webSockets === "close" ? host.abort(space, objectName) : host.evict(space, objectName);
export const listDurableObjectIds = async ({ space }: any) => host.store.names(space);
