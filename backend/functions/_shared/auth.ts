import {
  createRemoteJWKSet,
  jwtVerify,
  type JWTVerifyGetKey,
  type KeyLike,
} from "https://deno.land/x/jose@v5.2.0/index.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

export const RORK_ISSUER = "https://api.rork.com";

let defaultJWKS: JWTVerifyGetKey | undefined;
function rorkJWKS(): JWTVerifyGetKey {
  defaultJWKS ??= createRemoteJWKSet(new URL(`${RORK_ISSUER}/.well-known/jwks.json`));
  return defaultJWKS;
}

export interface RequireAuthOptions {
  /** Verification key or key resolver. Defaults to the Rork JWKS. */
  key?: KeyLike | Uint8Array | JWTVerifyGetKey;
  /** Expected `iss`. Defaults to {@link RORK_ISSUER}. */
  issuer?: string;
}

export class AuthError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "AuthError";
  }
}

export interface AuthUser {
  userId: string;
  email?: string;
  name?: string;
}

export async function requireAuth(
  req: Request,
  opts: RequireAuthOptions = {},
): Promise<AuthUser> {
  try {
    const header = req.headers.get("Authorization") ?? "";
    const match = /^Bearer\s+(\S+)\s*$/i.exec(header);
    const token = match?.[1];
    if (!token) throw new Error("Missing token");

    const key = opts.key ?? rorkJWKS();
    const issuer = opts.issuer ?? RORK_ISSUER;
    // Two overloads (static key vs resolver); the union is narrowed here.
    const { payload } = typeof key === "function"
      ? await jwtVerify(token, key, { issuer })
      : await jwtVerify(token, key, { issuer });
    if (typeof payload.sub !== "string" || payload.sub.length === 0) {
      throw new Error("Token has no subject");
    }
    return {
      userId: payload.sub,
      email: payload.email as string | undefined,
      name: payload.name as string | undefined,
    };
  } catch (err) {
    throw new AuthError(err instanceof Error ? err.message : "Authentication failed");
  }
}

export function createUserClient(req: Request) {
  return createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization")! } },
  });
}

export function createAdminClient() {
  return createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
}
