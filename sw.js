/* ConectaGP · service worker — instalável + shell offline + base para push */
const CACHE='conectagp-v1';
self.addEventListener('install',e=>{self.skipWaiting();});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()));});
self.addEventListener('fetch',e=>{
  const req=e.request; if(req.method!=='GET')return;
  const url=new URL(req.url); if(url.origin!==location.origin)return;
  if(url.pathname==='/config.js')return; /* sempre fresco */
  if(req.mode==='navigate'){
    e.respondWith(fetch(req).then(r=>{try{const c=r.clone();caches.open(CACHE).then(ca=>ca.put('/index.html',c));}catch(_){}return r;}).catch(()=>caches.match('/index.html')));
    return;
  }
  if(url.pathname.startsWith('/icons/')||/\.(webmanifest|png|svg|woff2?)$/.test(url.pathname)){
    e.respondWith(caches.match(req).then(c=>c||fetch(req).then(r=>{try{const cl=r.clone();caches.open(CACHE).then(ca=>ca.put(req,cl));}catch(_){}return r;})));
  }
});
/* Push (preparado; o envio real exige VAPID + backend) */
self.addEventListener('push',e=>{let d={};try{d=e.data?e.data.json():{};}catch(_){}
  const title=d.title||'ConectaGP',body=d.body||'',icon=d.icon||'/icons/brasil-192.png';
  e.waitUntil(self.registration.showNotification(title,{body,icon,badge:'/icons/brasil-192.png',data:d.url||'/'}));});
self.addEventListener('notificationclick',e=>{e.notification.close();
  e.waitUntil(clients.matchAll({type:'window'}).then(ws=>{for(const w of ws){if('focus'in w)return w.focus();}if(clients.openWindow)return clients.openWindow(e.notification.data||'/');}));});
