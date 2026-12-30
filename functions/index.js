const { initializeApp } = require('firebase-admin/app');
const { FieldValue, getFirestore } = require('firebase-admin/firestore');
const { HttpsError, onCall } = require('firebase-functions/v2/https');

const { chunk, validatePhoneNumbers } = require('./contact_matching');

initializeApp();
const db = getFirestore();

const MAX_PHONE_NUMBERS_PER_DAY = 500;
const FIRESTORE_IN_QUERY_LIMIT = 30;

exports.matchContacts = onCall(
  {
    region: 'me-west1',
    maxInstances: 10,
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError('unauthenticated', 'Sign in before matching contacts.');
    }

    let phoneNumbers;
    try {
      phoneNumbers = validatePhoneNumbers(request.data?.phoneNumbers);
    } catch (error) {
      throw new HttpsError('invalid-argument', error.message);
    }

    const day = new Date().toISOString().slice(0, 10);
    const usageRef = db.collection('_contactLookupUsage').doc(uid);
    await db.runTransaction(async (transaction) => {
      const usage = await transaction.get(usageRef);
      const previousCount =
        usage.exists && usage.get('day') === day
          ? Number(usage.get('numberCount')) || 0
          : 0;
      const nextCount = previousCount + phoneNumbers.length;

      if (nextCount > MAX_PHONE_NUMBERS_PER_DAY) {
        throw new HttpsError(
          'resource-exhausted',
          'Daily contact matching limit reached. Try again tomorrow.',
        );
      }

      transaction.set(usageRef, {
        day,
        numberCount: nextCount,
        updatedAt: FieldValue.serverTimestamp(),
      });
    });

    const matches = [];
    for (const phoneNumberChunk of chunk(
      phoneNumbers,
      FIRESTORE_IN_QUERY_LIMIT,
    )) {
      const snapshot = await db
        .collection('installed_users')
        .where('phoneNumber', 'in', phoneNumberChunk)
        .get();

      for (const userDoc of snapshot.docs) {
        if (userDoc.id !== uid) {
          matches.push({
            userId: userDoc.id,
            phoneNumber: userDoc.get('phoneNumber'),
          });
        }
      }
    }

    return { matches };
  },
);
