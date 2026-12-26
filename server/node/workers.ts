/** Stands in for "cloudflare:workers". */
export class DurableObject<Env = unknown> {
  constructor(
    protected ctx: any,
    protected env: Env,
  ) {}
}
