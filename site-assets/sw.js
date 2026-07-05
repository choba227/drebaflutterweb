// Service Worker pour Dréba VTC (site vitrine / admin sur taxidrive.org)
const CACHE_NAME = 'dreba-vtc-flutter-v3';
const urlsToCache = [
  '/',
  '/Icon/logo-web-192.png',
  '/Icon/logo-web-96.png'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME)
      .then((cache) => Promise.allSettled(
        urlsToCache.map((url) => cache.add(url).catch((error) => {
          console.warn(`⚠️ Impossible de mettre en cache ${url}:`, error);
          return null;
        })),
      ))
      .catch((error) => {
        console.error('❌ Erreur lors de l\'ouverture du cache:', error);
      }),
  );
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((cacheNames) => Promise.all(
      cacheNames.map((cacheName) => {
        if (cacheName !== CACHE_NAME) {
          console.log('🗑️ Suppression ancien cache:', cacheName);
          return caches.delete(cacheName);
        }
        return undefined;
      }),
    )),
  );
  self.clients.claim();
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  const url = new URL(request.url);

  if (url.protocol === 'chrome-extension:' ||
      url.protocol === 'chrome:' ||
      url.protocol === 'moz-extension:' ||
      url.protocol === 'data:' ||
      url.protocol === 'blob:' ||
      !url.protocol.startsWith('http')) {
    return;
  }

  if (request.method !== 'GET') {
    return;
  }

  event.respondWith(
    caches.match(request)
      .then((cached) => {
        if (cached) return cached;
        return fetch(request).then((response) => {
          if (response.status === 200 &&
              (url.protocol === 'http:' || url.protocol === 'https:')) {
            try {
              const responseToCache = response.clone();
              caches.open(CACHE_NAME).then((cache) => {
                cache.put(request, responseToCache).catch((error) => {
                  console.warn('⚠️ Impossible de mettre en cache:', request.url, error);
                });
              });
            } catch (error) {
              console.warn('⚠️ Erreur lors de la mise en cache:', request.url, error);
            }
          }
          return response;
        });
      })
      .catch(() => {
        if (request.mode === 'navigate') {
          return caches.match('/index.html').then((cached) =>
            cached || new Response('Hors ligne', {
              status: 503,
              statusText: 'Service Unavailable',
            }),
          );
        }
        return fetch(request);
      }),
  );
});

self.addEventListener('push', (event) => {
  const options = {
    body: event.data ? event.data.text() : 'Nouvelle notification Dréba VTC',
    icon: '/Icon/logo-web-192.png',
    badge: '/Icon/logo-web-96.png',
    vibrate: [200, 100, 200],
    tag: 'dreba-vtc-notification',
  };

  event.waitUntil(
    self.registration.showNotification('Dréba VTC', options),
  );
});
