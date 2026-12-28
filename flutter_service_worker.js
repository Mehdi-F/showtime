'use strict';
const MANIFEST = 'flutter-app-manifest';
const TEMP = 'flutter-temp-cache';
const CACHE_NAME = 'flutter-app-cache';

const RESOURCES = {"index.html": "7688e4a950dab7e5f2321a9629798fc2",
"/": "7688e4a950dab7e5f2321a9629798fc2",
"manifest.json": "f98abbe2cbce5da7d3a6fcb40eaf858a",
"version.json": "d8488e820702fde798557499610e02d4",
"flutter.js": "24bc71911b75b5f8135c949e27a2984e",
"assets/AssetManifest.bin": "483f70d9e19469e1b1b5164daf9972f9",
"assets/fonts/MaterialIcons-Regular.otf": "9ed976ee389d98c9564b1786f56d832c",
"assets/NOTICES": "d79b52e9399c5bd97fab51e954559b8f",
"assets/AssetManifest.bin.json": "1e9a2dbf74e9e1a1c8c08bb44ba10806",
"assets/assets/fonts/Inter-ExtraBold.ttf": "1cff194dea814f19fd9a3daee88cb672",
"assets/assets/fonts/Inter-Bold.ttf": "ba9feeb5e0fc5907e615de5192326d5d",
"assets/assets/fonts/Inter-Medium.ttf": "673b1da874cf1acafbd4d3b7e4693829",
"assets/assets/fonts/Inter-SemiBold.ttf": "dbe32f3a604bc74776c58787a5650f64",
"assets/assets/fonts/Inter-Regular.ttf": "ed71ab18a29b4cc0d47110c74d000122",
"assets/assets/sounds/check_halloween.wav": "afe18b62a9bc19e32f9910ceb1aebfaa",
"assets/assets/sounds/recap_crickets.wav": "0ed0e79874cb58926cdab68491b279e6",
"assets/assets/sounds/check_christmas.wav": "da46be05deeaf60e0c09276de53dbdbb",
"assets/assets/sounds/recap_days_2.mp3": "5f6b4da9160d3d5a779b9cdb46dbf8db",
"assets/assets/sounds/recap_ticket_3.wav": "a36eef43db300cab96f98c19565cc58b",
"assets/assets/sounds/recap_bell.wav": "70de7f1a06d21ebd7796366e70edb1fa",
"assets/assets/sounds/check_pride.wav": "fffb08841a13ffe6da10fd91d898af89",
"assets/assets/sounds/check_bastilleDay.wav": "18962c040b0aafd4ae355cf602a184b1",
"assets/assets/sounds/recap_till.wav": "ff186ac2e0d276e720862de5c2bdea17",
"assets/assets/sounds/uncheck.wav": "def5882e0b01bf1a6df9f6c33f2bf78c",
"assets/assets/sounds/complete.wav": "47af560946645a6167ff65201773f68a",
"assets/assets/sounds/check_pinkOctober.wav": "0bf5cf6d820d4f931f1ae59738eed2fe",
"assets/assets/sounds/favorite.wav": "fdb9da81908ea98b58ad45da932e45b9",
"assets/assets/sounds/recap_days_3.mp3": "cfdc33a49240773573ef0a03183b76a7",
"assets/assets/sounds/recap_credits.mp3": "63019170d8b7ecdb652870523a162793",
"assets/assets/sounds/add.wav": "92b656d349168c1364be28d5b8cc0a65",
"assets/assets/sounds/recap_poster.mp3": "e6f49b596ebae5470906500f3653f06b",
"assets/assets/sounds/dice.wav": "57c9808eb68a7fc36b259cd50c5ad986",
"assets/assets/sounds/check_valentine.wav": "c9edcb422a35b6c1879adb97c6d5b8a8",
"assets/assets/sounds/recap_ticket_1.wav": "c58a21598f92864af327111896110129",
"assets/assets/sounds/recap_leader.mp3": "4b708267f4638bb4843a2af6e624ac1c",
"assets/assets/sounds/recap_days_1.mp3": "5e9e94a029cfcdf3d21bbefcbd3869ad",
"assets/assets/sounds/check_newYear.wav": "4627d53cc7cf0adc455677a4c5f1be32",
"assets/assets/sounds/recap_ticket_2.wav": "354ef758811cb12e81530a11b2f28ab0",
"assets/assets/sounds/check.wav": "2a9974ef9dd0df201e273728e9e695f1",
"assets/assets/sounds/recap_curtain.mp3": "06b9ced10f005fe4961eeadccbd280c0",
"assets/shaders/stretch_effect.frag": "40d68efbbf360632f614c731219e95f0",
"assets/shaders/ink_sparkle.frag": "ecc85a2e95f5e9f53123dcaf8cb9b6ce",
"assets/packages/cupertino_icons/assets/CupertinoIcons.ttf": "33b7d9392238c04c131b6ce224e13711",
"assets/FontManifest.json": "c262b3a840c59e657e906082eccad71d",
"icons/Icon-192.png": "99209b400b5b9d68285944a1340e1204",
"icons/Icon-512.png": "7179dd885fc67560c9c4cd5e0d733d6e",
"icons/Icon-maskable-512.png": "af13b306368de0ec31d802c440950a95",
"icons/Icon-maskable-192.png": "a624b5c388f185985825d37f5dc2ce0a",
"canvaskit/skwasm.js": "8060d46e9a4901ca9991edd3a26be4f0",
"canvaskit/skwasm_heavy.js": "740d43a6b8240ef9e23eed8c48840da4",
"canvaskit/chromium/canvaskit.js": "a80c765aaa8af8645c9fb1aae53f9abf",
"canvaskit/chromium/canvaskit.js.symbols": "e2d09f0e434bc118bf67dae526737d07",
"canvaskit/chromium/canvaskit.wasm": "a726e3f75a84fcdf495a15817c63a35d",
"canvaskit/skwasm_heavy.js.symbols": "0755b4fb399918388d71b59ad390b055",
"canvaskit/canvaskit.js": "8331fe38e66b3a898c4f37648aaf7ee2",
"canvaskit/skwasm.js.symbols": "3a4aadf4e8141f284bd524976b1d6bdc",
"canvaskit/canvaskit.js.symbols": "a3c9f77715b642d0437d9c275caba91e",
"canvaskit/skwasm.wasm": "7e5f3afdd3b0747a1fd4517cea239898",
"canvaskit/skwasm_heavy.wasm": "b0be7910760d205ea4e011458df6ee01",
"canvaskit/canvaskit.wasm": "9b6a7830bf26959b200594729d73538e",
"favicon.png": "13e4b807a360ae7028aa5bf7920e4fe4",
"flutter_bootstrap.js": "edb7379b74fb500cb0bc60911e94bd6d",
"main.dart.js": "a964c142f952bd349b68f227b19e3f4c",
"favicon.svg": "ecf193b8aa59cfcb2cf74e7c5e079a1e"};
// The application shell files that are downloaded before a service worker can
// start.
const CORE = ["main.dart.js",
"index.html",
"flutter_bootstrap.js",
"assets/AssetManifest.bin.json",
"assets/FontManifest.json"];

// During install, the TEMP cache is populated with the application shell files.
self.addEventListener("install", (event) => {
  self.skipWaiting();
  return event.waitUntil(
    caches.open(TEMP).then((cache) => {
      return cache.addAll(
        CORE.map((value) => new Request(value, {'cache': 'reload'})));
    })
  );
});
// During activate, the cache is populated with the temp files downloaded in
// install. If this service worker is upgrading from one with a saved
// MANIFEST, then use this to retain unchanged resource files.
self.addEventListener("activate", function(event) {
  return event.waitUntil(async function() {
    try {
      var contentCache = await caches.open(CACHE_NAME);
      var tempCache = await caches.open(TEMP);
      var manifestCache = await caches.open(MANIFEST);
      var manifest = await manifestCache.match('manifest');
      // When there is no prior manifest, clear the entire cache.
      if (!manifest) {
        await caches.delete(CACHE_NAME);
        contentCache = await caches.open(CACHE_NAME);
        for (var request of await tempCache.keys()) {
          var response = await tempCache.match(request);
          await contentCache.put(request, response);
        }
        await caches.delete(TEMP);
        // Save the manifest to make future upgrades efficient.
        await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
        // Claim client to enable caching on first launch
        self.clients.claim();
        return;
      }
      var oldManifest = await manifest.json();
      var origin = self.location.origin;
      for (var request of await contentCache.keys()) {
        var key = request.url.substring(origin.length + 1);
        if (key == "") {
          key = "/";
        }
        // If a resource from the old manifest is not in the new cache, or if
        // the MD5 sum has changed, delete it. Otherwise the resource is left
        // in the cache and can be reused by the new service worker.
        if (!RESOURCES[key] || RESOURCES[key] != oldManifest[key]) {
          await contentCache.delete(request);
        }
      }
      // Populate the cache with the app shell TEMP files, potentially overwriting
      // cache files preserved above.
      for (var request of await tempCache.keys()) {
        var response = await tempCache.match(request);
        await contentCache.put(request, response);
      }
      await caches.delete(TEMP);
      // Save the manifest to make future upgrades efficient.
      await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
      // Claim client to enable caching on first launch
      self.clients.claim();
      return;
    } catch (err) {
      // On an unhandled exception the state of the cache cannot be guaranteed.
      console.error('Failed to upgrade service worker: ' + err);
      await caches.delete(CACHE_NAME);
      await caches.delete(TEMP);
      await caches.delete(MANIFEST);
    }
  }());
});
// The fetch handler redirects requests for RESOURCE files to the service
// worker cache.
self.addEventListener("fetch", (event) => {
  if (event.request.method !== 'GET') {
    return;
  }
  var origin = self.location.origin;
  var key = event.request.url.substring(origin.length + 1);
  // Redirect URLs to the index.html
  if (key.indexOf('?v=') != -1) {
    key = key.split('?v=')[0];
  }
  if (event.request.url == origin || event.request.url.startsWith(origin + '/#') || key == '') {
    key = '/';
  }
  // If the URL is not the RESOURCE list then return to signal that the
  // browser should take over.
  if (!RESOURCES[key]) {
    return;
  }
  // If the URL is the index.html, perform an online-first request.
  if (key == '/') {
    return onlineFirst(event);
  }
  event.respondWith(caches.open(CACHE_NAME)
    .then((cache) =>  {
      return cache.match(event.request).then((response) => {
        // Either respond with the cached resource, or perform a fetch and
        // lazily populate the cache only if the resource was successfully fetched.
        return response || fetch(event.request).then((response) => {
          if (response && Boolean(response.ok)) {
            cache.put(event.request, response.clone());
          }
          return response;
        });
      })
    })
  );
});
self.addEventListener('message', (event) => {
  // SkipWaiting can be used to immediately activate a waiting service worker.
  // This will also require a page refresh triggered by the main worker.
  if (event.data === 'skipWaiting') {
    self.skipWaiting();
    return;
  }
  if (event.data === 'downloadOffline') {
    downloadOffline();
    return;
  }
});
// Download offline will check the RESOURCES for all files not in the cache
// and populate them.
async function downloadOffline() {
  var resources = [];
  var contentCache = await caches.open(CACHE_NAME);
  var currentContent = {};
  for (var request of await contentCache.keys()) {
    var key = request.url.substring(origin.length + 1);
    if (key == "") {
      key = "/";
    }
    currentContent[key] = true;
  }
  for (var resourceKey of Object.keys(RESOURCES)) {
    if (!currentContent[resourceKey]) {
      resources.push(resourceKey);
    }
  }
  return contentCache.addAll(resources);
}
// Attempt to download the resource online before falling back to
// the offline cache.
function onlineFirst(event) {
  return event.respondWith(
    fetch(event.request).then((response) => {
      return caches.open(CACHE_NAME).then((cache) => {
        cache.put(event.request, response.clone());
        return response;
      });
    }).catch((error) => {
      return caches.open(CACHE_NAME).then((cache) => {
        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          throw error;
        });
      });
    })
  );
}
