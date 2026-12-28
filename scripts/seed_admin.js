const admin = require('firebase-admin');

const projectId = process.env.FIREBASE_PROJECT_ID;
if (!projectId) throw new Error('Set FIREBASE_PROJECT_ID');
if (!process.env.GOOGLE_APPLICATION_CREDENTIALS) {
  throw new Error('Set GOOGLE_APPLICATION_CREDENTIALS to a service account JSON file');
}

admin.initializeApp({
  credential: admin.credential.applicationDefault(),
  projectId,
});

async function main() {
  const email = process.argv[2];
  const password = process.argv[3];
  const name = process.argv[4] || 'IT Manager';
  if (!email || !password) {
    throw new Error(
      'Usage: node scripts/seed_admin.js admin@example.com "StrongPassword123" "IT Manager"',
    );
  }
  const credential = await admin.auth().createUser({
    email,
    password,
    displayName: name,
  });
  await admin.firestore().collection('users').doc(credential.uid).set({
    name,
    email,
    role: 'admin',
    campusId: '',
    phone: '',
    active: true,
  });
  console.log(`Created first admin ${email} (${credential.uid})`);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
