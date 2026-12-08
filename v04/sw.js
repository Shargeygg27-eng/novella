const CACHE='jeanne-charley-v04-web-2';
const base=new URL('./',self.location.href);
const storyURL=new URL('../ios/JeanneCharley/Game/Story.json',base).href;
const art=name=>new URL('../ios/JeanneCharley/Game/Assets.xcassets/'+name+'.imageset/art.jpg',base).href;
const icon=new URL('../ios/JeanneCharley/Game/Assets.xcassets/AppIcon.appiconset/AppIcon.png',base).href;
self.addEventListener('install',event=>event.waitUntil((async()=>{
 const cache=await caches.open(CACHE);
 await cache.addAll([base.href,new URL('index.html',base).href,new URL('manifest.webmanifest',base).href,storyURL,icon,art('cover_clean')]);
 await self.skipWaiting();
})()));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
 for(const key of await caches.keys())if(key.startsWith('jeanne-charley-v04-web-')&&key!==CACHE)await caches.delete(key);
 await self.clients.claim();
})()));
self.addEventListener('fetch',event=>{
 if(event.request.method!=='GET'||new URL(event.request.url).origin!==base.origin)return;
 const url=new URL(event.request.url);
 if(!url.pathname.startsWith(base.pathname)&&!url.pathname.startsWith(new URL('../ios/JeanneCharley/Game/',base).pathname))return;
 event.respondWith((async()=>{
  const cache=await caches.open(CACHE);
  const old=await cache.match(event.request);
  if(event.request.mode==='navigate'){try{const fresh=await fetch(event.request);if(fresh.ok){await cache.put(event.request,fresh.clone());return fresh;}}catch{}return old||await cache.match(base.href)||Response.error();}
  if(url.pathname.includes('/v04/new/')){try{return await fetch(event.request)}catch{return old||Response.error()}}
  if(old)return old;
  const fresh=await fetch(event.request);if(fresh.ok)await cache.put(event.request,fresh.clone());return fresh;
 })());
});
self.addEventListener('message',event=>{
 if(event.data?.type!=='download')return;
 event.waitUntil((async()=>{
 const send=(data)=>event.source?.postMessage(data);
 try{
  const cache=await caches.open(CACHE);
  const story=await (await cache.match(storyURL)).json();
  const names=[...new Set(story.map(n=>n.art)),'cover_clean'];
  let done=0;send({type:'progress',done,total:names.length});
  for(let i=0;i<names.length;i+=4){
   await Promise.all(names.slice(i,i+4).map(async name=>{const url=art(name);if(!await cache.match(url))await cache.add(url);done++;send({type:'progress',done,total:names.length});}));
  }
  send({type:'offline-ready'});
 }catch(e){send({type:'offline-error',message:String(e)});}
 })());
});