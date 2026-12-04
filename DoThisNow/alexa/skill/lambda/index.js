'use strict';
// The Do This Now Alexa skill (Alexa-hosted, Node.js).
// "Alexa, ask Do This Now what I should do", "...what's next", "...I'm in the
// family room and I have 20 minutes", then "something else" for another.
// "Alexa, tell Do This Now this is the family room" teaches an Echo its room.

const Alexa = require('ask-sdk-core');
const { answer, parseSpot, durationMinutes } = require('./answer');
const { loadSnapshot } = require('./relay');

let secrets;
try {
  secrets = require('./secrets'); // made by alexa/tools/setup.mjs, never committed
} catch (e) {
  secrets = null;
}

let persistence = null;
if (process.env.S3_PERSISTENCE_BUCKET) {
  const { S3PersistenceAdapter } = require('ask-sdk-s3-persistence-adapter');
  persistence = new S3PersistenceAdapter({ bucketName: process.env.S3_PERSISTENCE_BUCKET });
}

const REPROMPT = 'Say “something else”, or tell me where you are and how much time you have.';

function slot(handlerInput, name) {
  const s = Alexa.getSlot(handlerInput.requestEnvelope, name);
  if (!s) return null;
  const resolved = s.resolutions && s.resolutions.resolutionsPerAuthority
    && s.resolutions.resolutionsPerAuthority.find((r) => r.status.code === 'ER_SUCCESS_MATCH');
  return resolved ? resolved.values[0].value.name : s.value || null;
}

async function deviceRoom(handlerInput) {
  if (!persistence) return null;
  try {
    const attributes = await handlerInput.attributesManager.getPersistentAttributes();
    const id = Alexa.getDeviceId(handlerInput.requestEnvelope);
    return (attributes.devices || {})[id] || null;
  } catch (e) {
    return null;
  }
}

/** Answers a question and remembers it for "something else". */
async function reply(handlerInput, query) {
  const rb = handlerInput.responseBuilder;
  if (!secrets) return rb.speak('This skill isn’t set up yet. Run the setup on your computer first.').getResponse();
  let snapshot;
  try {
    snapshot = await loadSnapshot(secrets);
  } catch (e) {
    console.log('relay error', e.message);
    if (e.status === 404) {
      return rb.speak('Your phone hasn’t sent your list yet. Open Do This Now, go to Settings, then Alexa, and tap Send now.').getResponse();
    }
    return rb.speak('I couldn’t reach your list just now. Try again in a minute.').getResponse();
  }
  const session = handlerInput.attributesManager.getSessionAttributes();
  if (!query.spot && !query.room) {
    const room = await deviceRoom(handlerInput);
    if (room) query.spot = parseSpot(room, snapshot);
  }
  const result = answer(snapshot, query);
  session.last = { ...query, skip: query.skip || 0 };
  handlerInput.attributesManager.setSessionAttributes(session);
  rb.speak(result.text);
  if (result.more) rb.reprompt(REPROMPT);
  else rb.withShouldEndSession(true);
  return rb.getResponse();
}

function queryFromSlots(handlerInput, extra = {}) {
  const room = slot(handlerInput, 'room');
  return { minutes: durationMinutes(slot(handlerInput, 'duration')), room, ...extra };
}

const Launch = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'LaunchRequest',
  handle: (h) => reply(h, {}),
};

const WhatNow = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'IntentRequest'
    && Alexa.getIntentName(h.requestEnvelope) === 'WhatNowIntent',
  handle: (h) => {
    // A follow-up like "I have 20 minutes" keeps the room said a moment ago, and vice versa.
    const last = h.attributesManager.getSessionAttributes().last || {};
    const q = queryFromSlots(h);
    return reply(h, { minutes: q.minutes || last.minutes || null, room: q.room || last.room || null });
  },
};

const Next = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'IntentRequest'
    && Alexa.getIntentName(h.requestEnvelope) === 'NextIntent',
  handle: (h) => reply(h, queryFromSlots(h, { next: true })),
};

const SomethingElse = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'IntentRequest'
    && ['SomethingElseIntent', 'AMAZON.NextIntent'].includes(Alexa.getIntentName(h.requestEnvelope)),
  handle: (h) => {
    const last = h.attributesManager.getSessionAttributes().last || {};
    return reply(h, { ...last, skip: (last.skip || 0) + 1 });
  },
};

const SetRoom = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'IntentRequest'
    && Alexa.getIntentName(h.requestEnvelope) === 'SetRoomIntent',
  handle: async (h) => {
    const room = slot(h, 'room');
    const rb = h.responseBuilder;
    if (!persistence) return rb.speak('I can’t remember rooms in this setup.').getResponse();
    if (!room) return rb.speak('Which room is this Echo in?').reprompt('Which room is this Echo in?').getResponse();
    const attributes = await h.attributesManager.getPersistentAttributes();
    attributes.devices = attributes.devices || {};
    attributes.devices[Alexa.getDeviceId(h.requestEnvelope)] = room;
    h.attributesManager.setPersistentAttributes(attributes);
    await h.attributesManager.savePersistentAttributes();
    return rb.speak(`Got it. When you ask from this Echo, I’ll count you as in the ${room}, unless you say somewhere else.`).getResponse();
  },
};

const Help = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'IntentRequest'
    && Alexa.getIntentName(h.requestEnvelope) === 'AMAZON.HelpIntent',
  handle: (h) => h.responseBuilder
    .speak('Ask what you should do now, or say something like: I’m in the kitchen and I have 20 minutes. After an answer, say something else for another one. To teach this Echo its room, say: this is the family room.')
    .reprompt('What would you like?')
    .getResponse(),
};

const Stop = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'IntentRequest'
    && ['AMAZON.StopIntent', 'AMAZON.CancelIntent', 'AMAZON.NoIntent'].includes(Alexa.getIntentName(h.requestEnvelope)),
  handle: (h) => h.responseBuilder.speak('Okay.').withShouldEndSession(true).getResponse(),
};

const Fallback = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'IntentRequest'
    && Alexa.getIntentName(h.requestEnvelope) === 'AMAZON.FallbackIntent',
  handle: (h) => h.responseBuilder.speak('Sorry, I didn’t catch that. ' + REPROMPT).reprompt(REPROMPT).getResponse(),
};

const SessionEnded = {
  canHandle: (h) => Alexa.getRequestType(h.requestEnvelope) === 'SessionEndedRequest',
  handle: (h) => h.responseBuilder.getResponse(),
};

const Errors = {
  canHandle: () => true,
  handle: (h, error) => {
    console.log('error', error && error.stack);
    return h.responseBuilder.speak('Something went wrong. Try again in a minute.').getResponse();
  },
};

let builder = Alexa.SkillBuilders.custom()
  .addRequestHandlers(Launch, WhatNow, Next, SomethingElse, SetRoom, Help, Stop, Fallback, SessionEnded)
  .addErrorHandlers(Errors);
if (persistence) builder = builder.withPersistenceAdapter(persistence);

exports.handler = builder.lambda();
