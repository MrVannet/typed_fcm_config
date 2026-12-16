// Sample Firebase Cloud Messaging Service Worker for Flutter Web.
// Place at web/firebase-messaging-sw.js and replace placeholders with your
// Firebase Web app configuration (public client config only; NEVER private keys).

importScripts("https://www.gstatic.com/firebasejs/11.0.0/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/11.0.0/firebase-messaging-compat.js");

firebase.initializeApp({
  apiKey: "REPLACE_WITH_WEB_API_KEY",
  authDomain: "your-app-project.firebaseapp.com",
  projectId: "your-app-project",
  storageBucket: "your-app-project.appspot.com",
  messagingSenderId: "000000000000",
  appId: "1:000000000000:web:0000000000000000",
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title || payload.data?.title || "Notification";
  const body = payload.notification?.body || payload.data?.body || "";
  self.registration.showNotification(title, {
    body: body,
    data: payload.data || {},
  });
});
