import "npm:reflect-metadata@0.2.2"
import { BasicConstraintsExtension, X509Certificate } from "npm:@peculiar/x509@1.14.2"
import { createClient } from "npm:@supabase/supabase-js@2"

const bundle = "app.sisi.colorwalk"
const rootG3 = "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179"
function decode(s: string) {
  return Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), c => c.charCodeAt(0))
}
function object(s: string) { return JSON.parse(new TextDecoder().decode(decode(s))) }
function check(ok: unknown): asserts ok {
  if (!ok) throw Error("invalid transaction")
}

async function verify(jws: string, owner: string) {
  check(typeof jws === "string" && jws.length < 32000)
  const parts = jws.split(".")
  check(parts.length === 3 && parts.every(p => /^[A-Za-z0-9_-]+$/.test(p)))
  const header = object(parts[0])
  check(header.alg === "ES256" && !header.crit && Array.isArray(header.x5c) && header.x5c.length === 3)
  const [leaf, intermediate, root] = header.x5c.map((der: string) => new X509Certificate(decode(der))) as X509Certificate[]
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", root.rawData))
  check(Array.from(digest, x => x.toString(16).padStart(2, "0")).join("") === rootG3)
  check(leaf.issuer === intermediate.subject && intermediate.issuer === root.subject)
  check(intermediate.getExtension(BasicConstraintsExtension)?.ca && !leaf.getExtension(BasicConstraintsExtension)?.ca)
  check(leaf.getExtension("1.2.840.113635.100.6.11.1") && intermediate.getExtension("1.2.840.113635.100.6.2.1"))
  const key = await leaf.publicKey.export({ name: "ECDSA", namedCurve: "P-256" }, ["verify"])
  check(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, decode(parts[2]),
    new TextEncoder().encode(parts[0] + "." + parts[1])))
  const tx = object(parts[1])
  check(Number.isSafeInteger(tx.signedDate) && tx.signedDate > 0 && tx.signedDate <= Date.now() + 60000)
  check(tx.revocationDate == null || (Number.isSafeInteger(tx.revocationDate) && tx.revocationDate > 0 &&
    tx.revocationDate <= tx.signedDate))
  const date = new Date(tx.signedDate)
  check(date >= root.notBefore && date <= root.notAfter)
  check(await intermediate.verify({ publicKey: root.publicKey, date }))
  check(await leaf.verify({ publicKey: intermediate.publicKey, date }))
  check(tx.bundleId === bundle && tx.type === "Consumable" && tx.quantity === 1)
  check(tx.environment === "Production" || tx.environment === "Sandbox")
  check(tx.appAccountToken?.toLowerCase() === owner && tx.inAppOwnershipType === "PURCHASED")
  check(typeof tx.transactionId === "string" && /^[0-9]{1,40}$/.test(tx.transactionId))
  check(typeof tx.productId === "string" && /^[a-z]{16}$/.test(tx.productId))
  return tx
}

Deno.serve(async request => {
  const response = (status: number, data: unknown = {}) =>
    Response.json(data, { status, headers: { "Cache-Control": "no-store" } })
  if (request.method !== "POST") return response(405)
  if (Number(request.headers.get("content-length")) > 40000) return response(413)
  const token = request.headers.get("authorization")?.match(/^Bearer (.+)$/i)?.[1]
  if (!token) return response(401)
  const server = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } })
  const { data: { user }, error } = await server.auth.getUser(token)
  if (error || !user) return response(401)
  try {
    const input = await request.json()
    if (input.check === bundle) return response(200, { ready: true })
    const tx = await verify(input.jws, user.id)
    const { data, error } = await server.rpc("sisi_coins", {
      action: tx.revocationDate != null ? "refund" : "credit",
      payload: { owner: user.id, id: tx.transactionId, code: tx.productId,
        sandbox: tx.environment === "Sandbox", signed_at: tx.signedDate }
    })
    if (error || !data) {
      await server.rpc("sisi_signal", {topic_name: "store"})
      return response(503)
    }
    if (data.result === "closed") return response(403)
    return response(200, data)
  } catch { return response(400) }
})
