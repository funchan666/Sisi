import { createClient } from "npm:@supabase/supabase-js@2"

// Accept the baseline/progressive JPEG and non-fragmented MP4 formats exported by Sisi.
function jpeg(d: Uint8Array) {
  if (d[0] !== 255 || d[1] !== 216 || d.at(-2) !== 255 || d.at(-1) !== 217) return false
  const v = new DataView(d.buffer,d.byteOffset,d.byteLength)
  let frame = false
  for (let i=2; i+4<d.length;) {
    if (d[i] !== 255) return false
    const kind = d[i+1], size = v.getUint16(i+2)
    if (size<2 || i+2+size>d.length) return false
    if (kind===192 || kind===194) {
      if (size<8) return false
      const h=v.getUint16(i+5), w=v.getUint16(i+7)
      frame = w>0 && h>0 && w<=4096 && h<=4096
    }
    if (kind===218) return frame && i+size+4<d.length
    i += 2+size
  }
  return false
}

function movie(bytes: Uint8Array) {
  const v = new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength)
  const tag = (i:number) => String.fromCharCode(...bytes.subarray(i,i+4))
  let frames=false, video=false, header=false
  function boxes(start:number,end:number,level:string):boolean {
    let i=start
    while (i+8<=end) {
      let size=v.getUint32(i), b=i+8
      const type=tag(i+4)
      if (size===1) {
        if (i+16>end) return false
        size=Number(v.getBigUint64(b)); b+=8
      }
      const next=i+size
      if (next>end || next<b || type==="moof" || type==="mvex") return false
      if (level==="file" && type==="mdat" && next>b) frames=true
      if ((level==="file" && type==="moov") || (level==="moov" && type==="trak") ||
          (level==="trak" && type==="mdia")) {
        if (!boxes(b,next,type)) return false
      }
      if (level==="mdia" && type==="hdlr" && next-b>=12 && tag(b+8)==="vide") video=true
      if ((level==="moov" && type==="mvhd") || (level==="mdia" && type==="mdhd")) {
        if (bytes[b]>1) return false
        const wide=bytes[b]===1, p=b+(wide?20:12)
        if (p+(wide?12:8)>next) return false
        const ticks=v.getUint32(p)
        const duration=wide?Number(v.getBigUint64(p+4)):v.getUint32(p+4)
        if (!ticks || !duration || duration/ticks>20.1) return false
        if (type==="mvhd") header=true
      }
      i=next
    }
    return i===end
  }
  return tag(4)==="ftyp" && boxes(0,bytes.length,"file") && frames && header && video
}

Deno.serve(async req => {
  const reply = (status:number,data:unknown={}) => Response.json(data,{status,headers:{"Cache-Control":"no-store"}})
  if (req.method!=="POST") return reply(405)
  const token=req.headers.get("authorization")?.match(/^Bearer (.+)$/i)?.[1]
  if (!token) return reply(401)
  const server=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    {auth:{persistSession:false,autoRefreshToken:false}})
  const {data:{user},error}=await server.auth.getUser(token)
  if (error || !user) return reply(401)
  const len=Number(req.headers.get("content-length"))
  const type=req.headers.get("content-type")
  const upload=type==="video/mp4" || type==="image/jpeg"
  if (len>(upload ? (type==="video/mp4"?25000000:8000000) : 1024)) return reply(413)
  try {
    const input=upload ? null : await req.json()
    if (input?.topic && ["signin","post","messages","media","store","crash"].includes(input.topic)) {
      const {error}=await server.rpc("sisi_client_signal",{subject:user.id, topic_name:input.topic})
      return reply(error?503:200)
    }
    const kind=upload?"upload":input?.kind
    const key=upload?new URL(req.url).searchParams.get("key"):input?.key
    if (typeof key!=="string" || key.length>130 || !/^[a-z0-9./-]+$/.test(key) ||
        key.includes("..") || key.startsWith("/") || key.includes("//")) return reply(400)
    if (!upload && kind!=="program" && kind!=="walk") return reply(400)
    if (upload && (!key.startsWith(user.id+"/") || !key.endsWith(type==="video/mp4"?".mp4":".jpg"))) return reply(400)
    let bytes:Uint8Array|undefined
    if (upload) {
      const reader=req.body?.getReader()
      if (!reader) return reply(400)
      const limit=type==="video/mp4"?25000000:8000000
      const parts:Uint8Array[]=[]
      let count=0
      for (;;) {
        const part=await reader.read()
        if (part.done) break
        count+=part.value.byteLength
        if (count>limit) { await reader.cancel(); return reply(413) }
        parts.push(part.value)
      }
      bytes=new Uint8Array(count)
      let position=0
      for (const chunk of parts) { bytes.set(chunk,position); position+=chunk.byteLength }
      if ((len && len!==bytes.length) || !(type==="video/mp4"?movie(bytes):jpeg(bytes))) return reply(422)
    }
    const grant=await server.rpc("sisi_media",{subject:user.id, kind, object_key:key, amount:bytes?.length ?? 0})
    if (grant.error) return reply(grant.error.code==="P0001" || grant.error.code==="P0002"?403:503)
    if (grant.data!==true) return reply(429,{message:"media_quota"})
    const bucket=server.storage.from(kind==="program"?"sisi-programs":"walks")
    if (bytes) {
      const {error}=await bucket.upload(key,bytes,{contentType:type!,upsert:false,cacheControl:"0"})
      if (error) return reply(Number((error as {statusCode?:string}).statusCode)===409?409:503)
      return reply(201)
    }
    const signed=await bucket.createSignedUrl(key,kind==="program"?300:90)
    if (!signed.data || signed.error) return reply(503)
    return reply(200,{url:signed.data.signedUrl})
  } catch {
    await server.rpc("sisi_signal",{topic_name:"media"})
    return reply(503)
  }
})
