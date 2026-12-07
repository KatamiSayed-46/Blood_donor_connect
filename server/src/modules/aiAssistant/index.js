const express = require('express');
const { GoogleGenAI } = require('@google/genai');
const { requireAuth } = require('../../core/auth');
const db = require('../../core/db');

const router = express.Router();

const AI_MAX_MESSAGE_CHARS = 2000;
const AI_MAX_REQUESTS_PER_MINUTE = 20;
const aiUsage = new Map();

function consumeAiQuota(userId) {
  const now = Date.now();
  const current = aiUsage.get(userId);
  if (!current || now - current.startedAt >= 60_000) {
    aiUsage.set(userId, { startedAt: now, count: 1 });
    return true;
  }
  if (current.count >= AI_MAX_REQUESTS_PER_MINUTE) return false;
  current.count++;
  return true;
}

// ---- Language detection ------------------------------------------------------------
// Bangla script -> Bangla. Bangla written in English letters ("Banglish") or a mix -> Bangla.
// Plain English -> English.
const BANGLISH = new Set(
  (
    'ami amar amake apni apnar apnake tumi tomar tomake se tar ki kii keno kivabe kibhabe kemne kothay kothai ' +
    'kobe koto kon kono ache achhe nai nei na hobe hoy hoi korbo korte kori koren korben parbo pari paren parben ' +
    'dite dibo debo diben dorkar lagbe lagche chai chacchi jabe jaw jete khabo khete rokto roktho rakto roktodan ' +
    'roktodaan grup jonno theke ar ekhon khub onek valo bhalo vai bhai apu dada bolen bolun bolo janen janaben ' +
    'shathe sathe por pore age jogyo joggo upokar upokarita bhoy voy osudh oshudh oshukh rog matha ghora din mash ' +
    'bochor boyos ojon'
  ).split(' ')
);
const ENGLISH = new Set(
  (
    'the is are am was were be can could should would will what when where why how who which do does did ' +
    'i you he she we they my your blood donate donating donation donor need needed find please help ' +
    'about for with from after before often eligible safe it this that a an to of in on and or'
  ).split(' ')
);

function detectLanguage(text) {
  if (/[ঀ-৿]/.test(text)) return 'bn';
  const words = text.toLowerCase().match(/[a-z]+/g) || [];
  const bangla = words.filter((w) => BANGLISH.has(w)).length;
  const english = words.filter((w) => ENGLISH.has(w) && !BANGLISH.has(w)).length;
  if (bangla >= 2 || (bangla >= 1 && bangla >= english)) return 'bn';
  return 'en';
}

const BANGLA_DISTRICT_ALIASES = new Map([
  ['ঢাকা', 'Dhaka'],
  ['ঢাকায়', 'Dhaka'],
  ['ঢাকাতে', 'Dhaka'],
  ['চট্টগ্রাম', 'Chattogram'],
  ['চট্টগ্রামে', 'Chattogram'],
  ['চাটগাঁ', 'Chattogram'],
  ['সিলেট', 'Sylhet'],
  ['সিলেটে', 'Sylhet'],
  ['রাজশাহী', 'Rajshahi'],
  ['খুলনা', 'Khulna'],
  ['বরিশাল', 'Barishal'],
  ['ময়মনসিংহ', 'Mymensingh'],
  ['রংপুর', 'Rangpur'],
  ['কুমিল্লা', 'Cumilla'],
  ['গাজীপুর', 'Gazipur'],
  ['নারায়ণগঞ্জ', 'Narayanganj'],
  ['কক্সবাজার', "Cox's Bazar"],
  ['যশোর', 'Jashore'],
]);
const LEGACY_DISTRICT_ALIASES = new Map([
  ['Chittagong', 'Chattogram'],
  ['Barisal', 'Barishal'],
  ['Comilla', 'Cumilla'],
  ['Jessore', 'Jashore'],
  ['Bogra', 'Bogura'],
  ['Jhalakati', 'Jhalokati'],
  ['Jhalakathi', 'Jhalokati'],
]);

function extractBloodGroup(text) {
  const match = text.match(/(?:^|[^\p{L}\p{N}])(AB|A|B|O)\s*([+-]|positive|negative|pos|neg)(?=$|[^\p{L}\p{N}])/iu);
  if (!match) return null;
  const sign = /^[+-]$/.test(match[2]) ? match[2] : /^(?:positive|pos)$/i.test(match[2]) ? '+' : '-';
  return `${match[1].toUpperCase()}${sign}`;
}

function isDonorSearch(text) {
  return /(?:\b(?:need|find|search|looking for|donor|donors|blood|lagbe|dorkar|khuj|chai|rokto|roktodan)\b|রক্ত|ডোনার|লাগবে|দরকার|খুঁজ|চাই)/iu.test(
    text
  );
}

function extractDistrict(text, districts) {
  const lower = text.toLocaleLowerCase();
  const match = districts
    .map((district) => String(district))
    .sort((a, b) => b.length - a.length)
    .find((district) => lower.includes(district.toLocaleLowerCase()));
  if (match) return match;

  for (const [alias, district] of LEGACY_DISTRICT_ALIASES) {
    if (lower.includes(alias.toLocaleLowerCase())) return district;
  }
  for (const [alias, district] of BANGLA_DISTRICT_ALIASES) {
    if (text.includes(alias)) return district;
  }
  return null;
}

async function findDonorsForMessage(text) {
  if (!isDonorSearch(text)) return null;
  const bloodGroup = extractBloodGroup(text);
  if (!bloodGroup) return null;
  const [districtRows] = await db.query('SELECT DISTINCT district FROM donor_profiles WHERE district IS NOT NULL');
  const district = extractDistrict(
    text,
    districtRows.map((row) => row.district)
  );
  const where = ['d.blood_group=?', 'd.is_available=1', 'u.is_suspended=0'];
  const params = [bloodGroup];
  if (district) {
    where.push('d.district=?');
    params.push(district);
  }
  const [rows] = await db.query(
    `SELECT d.donor_id,d.blood_group,d.district,d.area,d.is_available,u.name,
            (SELECT ROUND(AVG(stars),1) FROM ratings WHERE target_type='donor' AND target_id=u.user_id) AS rating
       FROM donor_profiles d JOIN users u ON u.user_id=d.user_id
      WHERE ${where.join(' AND ')}
      ORDER BY rating IS NULL, rating DESC, u.name
      LIMIT 10`,
    params
  );
  return { bloodGroup, district, donors: rows };
}

// ---- Offline answers (used when no API key is set, or the API fails) ------------------
// Each topic: keywords (English, Bangla script, Banglish) and answers in both languages.
const TOPICS = [
  {
    id: 'greeting',
    keys: ['hi', 'hello', 'hey', 'salam', 'assalamu', 'হাই', 'হ্যালো', 'সালাম', 'আসসালামু', 'kemon acho', 'কেমন আছ'],
    en: 'Hello! I can help you find donors, create a blood request, and answer general questions about blood donation. What would you like to know?',
    bn: 'আসসালামু আলাইকুম! আমি ডোনার খুঁজে পেতে, রক্তের অনুরোধ তৈরি করতে এবং রক্তদান সম্পর্কে সাধারণ প্রশ্নের উত্তর দিতে সাহায্য করতে পারি। আপনি কী জানতে চান?',
  },
  {
    id: 'medical',
    keys: [
      'medicine',
      'disease',
      'diabetes',
      'pressure',
      'pregnan',
      'tattoo',
      'covid',
      'fever',
      'illness',
      'surgery',
      'ওষুধ',
      'অসুখ',
      'রোগ',
      'ডায়াবেটিস',
      'প্রেশার',
      'রক্তচাপ',
      'গর্ভ',
      'ট্যাটু',
      'জ্বর',
      'অস্ত্রোপচার',
      'osudh',
      'oshudh',
      'oshukh',
      'diabetis',
      'jor',
    ],
    en: 'Whether you can donate with a health condition, medicine, pregnancy or a recent tattoo depends on your situation, so please ask a doctor or your blood bank. They decide eligibility after a short check-up. You can also read "Who can donate?" in the Learn section for general guidance.',
    bn: 'কোনো অসুখ, ওষুধ সেবন, গর্ভাবস্থা বা সাম্প্রতিক ট্যাটু থাকলে রক্ত দিতে পারবেন কি না, তা আপনার অবস্থার ওপর নির্ভর করে। তাই অনুগ্রহ করে চিকিৎসক বা ব্লাড ব্যাংকের পরামর্শ নিন; তাঁরা সংক্ষিপ্ত স্বাস্থ্য পরীক্ষার পর সিদ্ধান্ত নেন। সাধারণ নির্দেশনার জন্য "জানুন" অংশে "কারা রক্ত দিতে পারেন?" লেখাটি পড়তে পারেন।',
  },
  {
    id: 'interval',
    keys: [
      'how often',
      'how many months',
      'how long after',
      'again',
      'interval',
      'gap',
      'next donation',
      'কত দিন',
      'কত মাস',
      'আবার রক্ত',
      'বিরতি',
      'পরবর্তী',
      'koto din',
      'koto mash',
      'abar',
    ],
    en: 'Many blood banks in Bangladesh ask for a gap of about 4 months (120 days) between whole-blood donations. Your donation cycle in the "Me" tab shows a reference date, but your blood bank has the final say.',
    bn: 'বাংলাদেশের অনেক ব্লাড ব্যাংক পূর্ণ রক্তদানের মাঝে প্রায় ৪ মাস (১২০ দিন) বিরতি রাখতে বলে। "আমি" ট্যাবের রক্তদান চক্রে একটি রেফারেন্স তারিখ দেখানো হয়, তবে চূড়ান্ত সিদ্ধান্ত আপনার ব্লাড ব্যাংকের।',
  },
  {
    id: 'eligibility',
    keys: [
      'eligib',
      'who can donate',
      'can i donate',
      'age',
      'weight',
      'requirement',
      'যোগ্য',
      'কারা রক্ত',
      'দিতে পারব',
      'দিতে পারি',
      'বয়স',
      'ওজন',
      'jogyo',
      'joggo',
      'dite parbo',
      'dite pari',
      'boyos',
      'ojon',
    ],
    en: 'General guidance in Bangladesh: age 18–60, weight at least 50 kg, and feeling well on the day. The blood bank checks your haemoglobin and blood pressure first and makes the final decision. See "Who can donate?" in the Learn section for details.',
    bn: 'বাংলাদেশে সাধারণ নির্দেশনা হলো: বয়স ১৮–৬০ বছর, ওজন অন্তত ৫০ কেজি এবং রক্তদানের দিন সুস্থ থাকা। ব্লাড ব্যাংক আগে আপনার হিমোগ্লোবিন ও রক্তচাপ পরীক্ষা করে চূড়ান্ত সিদ্ধান্ত নেয়। বিস্তারিত জানতে "জানুন" অংশে "কারা রক্ত দিতে পারেন?" দেখুন।',
  },
  {
    id: 'before',
    keys: ['before donat', 'prepare', 'eat before', 'রক্তদানের আগে', 'আগে কী', 'প্রস্তুতি', 'age ki', 'ager din'],
    en: 'Before donating: sleep well, eat a normal meal 2–3 hours before, avoid very oily food, drink extra water, and bring your ID.',
    bn: 'রক্তদানের আগে ভালোভাবে ঘুমান, ২–৩ ঘণ্টা আগে স্বাভাবিক খাবার খান, খুব তৈলাক্ত খাবার এড়িয়ে চলুন, বেশি করে পানি পান করুন এবং পরিচয়পত্র সঙ্গে নিন।',
  },
  {
    id: 'after',
    keys: ['after donat', 'dizzy', 'rest', 'রক্তদানের পরে', 'পরে কী', 'মাথা ঘোরা', 'বিশ্রাম', 'pore ki', 'matha ghora'],
    en: 'After donating: rest for 10–15 minutes, drink plenty of fluids, keep the bandage on for a few hours and avoid heavy lifting with that arm for the day. If you feel dizzy, lie down with your feet raised; if you feel unwell, contact the blood bank or a doctor.',
    bn: 'রক্তদানের পর ১০–১৫ মিনিট বিশ্রাম নিন, বেশি করে পানি পান করুন, কয়েক ঘণ্টা ব্যান্ডেজ রাখুন এবং সেদিন ওই হাতে ভারী কিছু তুলবেন না। মাথা ঘোরালে পা উঁচু করে শুয়ে পড়ুন; অসুস্থ বোধ করলে ব্লাড ব্যাংক বা চিকিৎসকের সঙ্গে যোগাযোগ করুন।',
  },
  {
    id: 'groups',
    keys: [
      'compatib',
      'universal',
      'which group',
      'blood group',
      'negative',
      'who can receive',
      'গ্রুপ',
      'ইউনিভার্সাল',
      'নেগেটিভ',
      'কে কাকে',
      'grup',
      'group',
      'kon group',
    ],
    en: 'O− red cells can go to any group, so O− donors are called universal donors; AB+ patients can receive from any group. Negative groups are rare in Bangladesh. The hospital always cross-matches blood before a transfusion. See "Blood groups" in the Learn section.',
    bn: 'O− গ্রুপের লোহিত কণিকা যেকোনো গ্রুপকে দেওয়া যায়, তাই O− রক্তদাতাদের ইউনিভার্সাল ডোনার বলা হয়; আর AB+ রোগী যেকোনো গ্রুপের রক্ত নিতে পারেন। বাংলাদেশে নেগেটিভ গ্রুপগুলো বিরল। রক্ত দেওয়ার আগে হাসপাতাল সবসময় ক্রস-ম্যাচিং করে। বিস্তারিত জানতে "জানুন" অংশে "রক্তের গ্রুপ" দেখুন।',
  },
  {
    id: 'benefits',
    keys: ['benefit', 'why donate', 'why should', 'উপকার', 'কেন রক্ত', 'কেন দেব', 'upokar', 'keno rokto'],
    en: 'One donation can help up to three patients. Regular voluntary donors keep blood supplies safe for accidents, surgery, childbirth and thalassemia care, and every donation includes a free basic health check.',
    bn: 'একবারের রক্তদানে তিনজন পর্যন্ত রোগী উপকৃত হতে পারেন। নিয়মিত স্বেচ্ছা রক্তদাতারা দুর্ঘটনা, অস্ত্রোপচার, সন্তান প্রসব ও থ্যালাসেমিয়ার চিকিৎসার জন্য নিরাপদ রক্তের জোগান নিশ্চিত করেন। প্রতিবার রক্তদানের সময় একটি প্রাথমিক স্বাস্থ্য পরীক্ষাও হয়ে যায়।',
  },
  {
    id: 'chain',
    keys: ['emergency', 'chain', 'urgent', 'critical', 'জরুরি', 'চেইন', 'ইমার্জেন্সি', 'joruri'],
    en: 'For urgent and critical requests, the app contacts the 5 best-matched donors first. If nobody responds in 10 minutes it moves to the next group, and it stops as soon as enough donors accept.',
    bn: 'জরুরি ও অতি জরুরি অনুরোধে অ্যাপটি প্রথমে সবচেয়ে উপযুক্ত ৫ জন ডোনারকে জানায়। ১০ মিনিটে কেউ সাড়া না দিলে পরের গ্রুপকে জানায় এবং যথেষ্ট ডোনার রাজি হলেই থেমে যায়।',
  },
  {
    id: 'verify',
    keys: ['verify', 'verified', 'fake', 'scam', 'যাচাই', 'ভুয়া', 'প্রতারণা', 'jachai', 'vua', 'bhua'],
    en: 'A request shows "Verified" when the requester has a verified phone number and has added a hospital contact. Admins can also verify requests. If a request looks suspicious, open it and choose Report from the ⋮ menu.',
    bn: 'অনুরোধকারীর ফোন নম্বর যাচাই করা থাকলে এবং হাসপাতালের যোগাযোগ নম্বর দিলে অনুরোধে "যাচাইকৃত" দেখায়। অ্যাডমিনও অনুরোধ যাচাই করতে পারেন। কোনো অনুরোধ সন্দেহজনক মনে হলে সেটি খুলে ⋮ মেনু থেকে "রিপোর্ট করুন" বেছে নিন।',
  },
  {
    id: 'find',
    keys: [
      'find',
      'search',
      'need blood',
      'blood needed',
      'request',
      'donor',
      'where can',
      'ডোনার',
      'রক্ত লাগবে',
      'রক্ত দরকার',
      'খুঁজ',
      'অনুরোধ',
      'কোথায় পাব',
      'lagbe',
      'dorkar',
      'khuj',
      'kothay pabo',
      'kothai pabo',
    ],
    en: 'Tap "Request blood" on the Requests tab, choose the blood group, hospital, district and time. You can also search the Donors tab by blood group, district or distance. Mark the request Urgent or Critical to start the emergency donor chain.',
    bn: '"অনুরোধ" ট্যাবে "রক্তের অনুরোধ" চাপুন এবং রক্তের গ্রুপ, হাসপাতাল, জেলা ও সময় দিন। "ডোনার" ট্যাবে রক্তের গ্রুপ, জেলা বা দূরত্ব দিয়েও ডোনার খুঁজতে পারেন। অনুরোধটি জরুরি বা অতি জরুরি চিহ্নিত করলে ইমার্জেন্সি ডোনার চেইন চালু হবে।',
  },
  {
    id: 'thanks',
    keys: ['thank', 'thanks', 'ধন্যবাদ', 'dhonnobad', 'thx'],
    en: 'You are welcome! Thank you for supporting blood donation.',
    bn: 'আপনাকেও ধন্যবাদ! রক্তদানের পাশে থাকার জন্য কৃতজ্ঞতা।',
  },
];

const FALLBACK = {
  en: 'I can help with finding donors, creating requests, the emergency chain, verification and general blood-donation questions. For medical questions, please consult a doctor or your blood bank.',
  bn: 'আমি ডোনার খোঁজা, অনুরোধ তৈরি, ইমার্জেন্সি চেইন, যাচাই এবং রক্তদান সম্পর্কে সাধারণ প্রশ্নে সাহায্য করতে পারি। চিকিৎসা সংক্রান্ত প্রশ্নের জন্য অনুগ্রহ করে চিকিৎসক বা ব্লাড ব্যাংকের পরামর্শ নিন।',
};

function offlineReply(text, lang) {
  const t = ` ${text.toLowerCase()} `;
  const topic = TOPICS.find((x) =>
    x.keys.some((k) => (/^[a-z]+$/.test(k) && k.length <= 4 ? new RegExp(`\\b${k}\\b`).test(t) : t.includes(k)))
  );
  return (topic || FALLBACK)[lang];
}

const MAX_FOLLOW_UP_SUGGESTIONS = 4;

function normalizeQuestion(text) {
  return String(text || '')
    .toLocaleLowerCase()
    .replace(/[؟?!。、,.;:]+/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

function normalizeSuggestions(value, messages = []) {
  const asked = new Set(
    messages.filter((message) => message.role === 'user').map((message) => normalizeQuestion(message.content))
  );
  const seen = new Set();
  return (Array.isArray(value) ? value : [])
    .map((item) => (typeof item === 'string' ? item.trim() : ''))
    .filter((item) => item.length >= 8 && item.length <= 180)
    .filter((item) => {
      const normalized = normalizeQuestion(item);
      if (!normalized || asked.has(normalized) || seen.has(normalized)) return false;
      seen.add(normalized);
      return true;
    })
    .slice(0, MAX_FOLLOW_UP_SUGGESTIONS);
}

function suggestionLanguage(text) {
  if (/[ঀ-৿]/.test(text)) return 'bn';
  return detectLanguage(text) === 'bn' ? 'banglish' : 'en';
}

function fallbackSuggestions({ last, reply, messages = [] }) {
  const language = suggestionLanguage(last);
  const userTopic = String(last || '').toLocaleLowerCase();
  const isDonor = /register|registration|profile|available|ডোনার|নিবন্ধ|প্রোফাইল|উপলভ্য|donor|roktodan|rokto|দাতা/.test(userTopic);
  const isRequest = /request|রক্তের অনুরোধ|অনুরোধ|hospital|হাসপাতাল|urgent|জরুরি|blood need|প্রয়োজন/.test(userTopic);
  const isVerification = /verif|otp|যাচাই|ভেরিফ|phone|email|ফোন|ইমেইল/.test(userTopic);
  const isHistory = /history|donation|record|ইতিহাস|রক্তদান|রেকর্ড/.test(userTopic);
  const candidates = {
    en: isRequest
      ? ['How do I create a blood request?', 'How can I check a request’s status?', 'How does the emergency donor chain work?', 'How can I find matching donors?']
      : isVerification
        ? ['How do I verify my email or phone?', 'What should I do if my OTP expires?', 'How can I update my donor profile?', 'Where can I view my donation history?']
        : isHistory
          ? ['Where can I view my donation history?', 'How do I record a donation?', 'How can I update my donor availability?', 'How can I find a donor?']
          : isDonor
            ? ['What information is required for donor registration?', 'How can I update my donor profile?', 'How can I make myself available for donation?', 'Where can I view my donation history?']
            : ['How can I find a donor?', 'How do I create a blood request?', 'How can I update my donor profile?', 'How does the emergency donor chain work?'],
    bn: isRequest
      ? ['রক্তের অনুরোধ কীভাবে তৈরি করব?', 'অনুরোধের অবস্থা কোথায় দেখব?', 'ইমার্জেন্সি ডোনার চেইন কীভাবে কাজ করে?', 'মিল থাকা ডোনার কীভাবে খুঁজব?']
      : isVerification
        ? ['ইমেইল বা ফোন কীভাবে যাচাই করব?', 'OTP-এর সময় শেষ হলে কী করব?', 'ডোনার প্রোফাইল কীভাবে আপডেট করব?', 'রক্তদানের ইতিহাস কোথায় দেখব?']
        : isHistory
          ? ['রক্তদানের ইতিহাস কোথায় দেখব?', 'রক্তদান কীভাবে রেকর্ড করব?', 'ডোনারের উপলভ্যতা কীভাবে আপডেট করব?', 'ডোনার কীভাবে খুঁজব?']
          : isDonor
            ? ['ডোনার নিবন্ধনের জন্য কী তথ্য লাগবে?', 'ডোনার প্রোফাইল কীভাবে আপডেট করব?', 'রক্তদানের জন্য নিজেকে কীভাবে উপলভ্য করব?', 'রক্তদানের ইতিহাস কোথায় দেখব?']
            : ['ডোনার কীভাবে খুঁজব?', 'রক্তের অনুরোধ কীভাবে তৈরি করব?', 'ডোনার প্রোফাইল কীভাবে আপডেট করব?', 'ইমার্জেন্সি ডোনার চেইন কীভাবে কাজ করে?'],
    banglish: isRequest
      ? ['Blood request kivabe create korbo?', 'Request er status kivabe dekhbo?', 'Emergency donor chain kivabe kaj kore?', 'Matching donor kivabe khujbo?']
      : isVerification
        ? ['Email ba phone kivabe verify korbo?', 'OTP expire hole ki korbo?', 'Donor profile kivabe update korbo?', 'Donation history kothay dekhbo?']
        : isHistory
          ? ['Donation history kothay dekhbo?', 'Donation kivabe record korbo?', 'Donor availability kivabe update korbo?', 'Donor kivabe khujbo?']
          : isDonor
            ? ['Donor registration er jonno ki information lagbe?', 'Donor profile kivabe update korbo?', 'Donation er jonno available kivabe korbo?', 'Donation history kothay dekhbo?']
            : ['Donor kivabe khujbo?', 'Blood request kivabe create korbo?', 'Donor profile kivabe update korbo?', 'Emergency donor chain kivabe kaj kore?'],
  }[language];
  return normalizeSuggestions(candidates, messages);
}

// ---- Gemini (optional) ------------------------------------------------------------------
// Set GEMINI_API_KEY in the backend environment. The key is never sent to Flutter.
const geminiApiKey = String(process.env.GEMINI_API_KEY || '').trim();
const gemini = geminiApiKey ? new GoogleGenAI({ apiKey: geminiApiKey }) : null;
const MODEL = process.env.GEMINI_MODEL || 'gemini-3.5-flash-lite';

const SYSTEM = `You are the assistant inside "Blood Donor Connect", an app in Bangladesh that connects voluntary blood donors with people who need blood.

Focus on blood donation, donor eligibility in general terms, blood requests, and how to use the app: creating a request (blood group, units, hospital, district, date/time, urgency), searching donors, accepting requests, the emergency donor chain (best 5 donors first, next group after 10 minutes), verified requests, emergency squads, the Learn section and the community feed.

Medical caution: share only general, widely accepted information. Never diagnose, never prescribe, and never decide whether a specific person can donate; tell them to consult a doctor or their blood bank, which makes the final decision. In an emergency, tell them to contact the hospital directly.

Language: reply in the language of the user's latest message. If it is in Bangla script, reply in Bangla. If it is in English, reply in English. If it is Bangla written in English letters (Banglish) or a mix of Bangla and English, reply in Bangla using Bangla script. Bangla replies must use correct, natural, standard Bangla grammar and spelling.

Style: friendly and practical, under 120 words, plain text without Markdown headings.`;

function geminiContents(messages) {
  return messages.map((message) => ({
    role: message.role === 'assistant' ? 'model' : 'user',
    parts: [{ text: message.content }],
  }));
}

function responseText(response) {
  return String(response?.text || '').trim() || null;
}

async function askGemini(messages, lang) {
  const response = await gemini.models.generateContent({
    model: MODEL,
    contents: geminiContents(messages),
    config: {
      systemInstruction: `${SYSTEM}\n\nReply in ${lang === 'bn' ? 'Bangla (Bangla script)' : 'English'}.`,
      temperature: 0.35,
      maxOutputTokens: 700,
    },
  });
  return responseText(response);
}

async function askGeminiSuggestions(messages, latestReply, latestUserMessage) {
  const response = await gemini.models.generateContent({
    model: MODEL,
    contents: [{
      role: 'user',
      parts: [{
        text: JSON.stringify({
          latestUserMessage,
          latestAssistantResponse: latestReply,
          recentConversation: messages.slice(-8),
        }),
      }],
    }],
    config: {
      systemInstruction: 'You generate exactly 3 or 4 short follow-up questions for Blood Donor Connect. Use the latest user message, latest assistant answer and recent conversation. Only suggest real app capabilities: donor registration/profile/availability, donor search, blood requests and status, emergency donor chain, email/phone verification, donation history, Learn content, community, or contacting a donor. Do not invent features. Do not repeat any user question. Use the same language as the latest user message: English, Bangla script, or Banglish (Bangla written with English letters). Return a JSON array of question strings only.',
      responseMimeType: 'application/json',
      temperature: 0.25,
      maxOutputTokens: 300,
    },
  });
  const text = responseText(response) || '';
  const json = text.match(/\[[\s\S]*\]/)?.[0];
  if (!json) return [];
  try {
    return normalizeSuggestions(JSON.parse(json), messages);
  } catch (_) {
    return [];
  }
}

router.post('/chat', requireAuth, async (req, res) => {
  if (!consumeAiQuota(req.user.id)) {
    return res.status(429).json({ error: 'AI usage limit reached. Try again in a minute.', code: 'AI_RATE_LIMITED' });
  }
  const history = Array.isArray(req.body.messages)
    ? req.body.messages.slice(-10)
    : [{ role: 'user', content: String(req.body.message || '') }];
  const messages = history
    .map((m) => ({ role: m.role === 'assistant' ? 'assistant' : 'user', content: String(m.content || '').trim() }))
    .filter((m) => m.content)
    .map((m) => ({ ...m, content: m.content.slice(0, AI_MAX_MESSAGE_CHARS) }));
  while (messages.length && messages[0].role !== 'user') messages.shift();
  const last = [...messages].reverse().find((m) => m.role === 'user')?.content || '';
  if (!last) return res.status(400).json({ error: 'Message required' });

  const lang = detectLanguage(last);
  const search = await findDonorsForMessage(last);
  if (search) {
    const location = search.district ? ` in ${search.district}` : '';
    const reply =
      lang === 'bn'
        ? search.donors.length
          ? `${search.bloodGroup} গ্রুপের${search.district ? ` ${search.district} এলাকায়` : ''} ${search.donors.length} জন উপলভ্য ডোনার পাওয়া গেছে। তালিকাটি অ্যাপের বর্তমান ডেটা থেকে নেওয়া।`
          : `${search.bloodGroup} গ্রুপের${search.district ? ` ${search.district} এলাকায়` : ''} কোনো উপলভ্য ডোনার পাওয়া যায়নি। অন্য জেলা বা পরে আবার চেষ্টা করুন।`
        : search.donors.length
          ? `I found ${search.donors.length} available ${search.bloodGroup} donor${search.donors.length === 1 ? '' : 's'}${location}. These results come from the current donor records in the app.`
          : `I couldn't find an available ${search.bloodGroup} donor${location}. Try another district or check again later.`;
    return res.json({
      reply,
      suggestions: fallbackSuggestions({ last, reply, messages }),
      lang,
      source: 'database',
      donors: search.donors,
      blood_group: search.bloodGroup,
      district: search.district,
    });
  }

  if (gemini) {
    try {
      const reply = await askGemini(messages, lang);
      if (reply) {
        let suggestions = fallbackSuggestions({ last, reply, messages });
        try {
          const generated = await askGeminiSuggestions(messages, reply, last);
          if (generated.length >= 3) suggestions = generated;
        } catch (e) {
          console.warn('Follow-up suggestion API failed, using contextual fallback:', e.message);
        }
        return res.json({ reply, suggestions, lang, source: 'gemini' });
      }
    } catch (e) {
      console.warn('Gemini API failed, using offline answers:', e.message);
    }
  }
  const reply = offlineReply(last, lang);
  res.json({
    reply,
    suggestions: fallbackSuggestions({ last, reply, messages }),
    lang,
    source: 'offline',
    warning: gemini ? 'Gemini is temporarily unavailable; this is offline guidance.' : 'Gemini API key is not configured; this is offline guidance.',
  });
});

// Short awareness post for the community feed
router.post('/awareness-post', requireAuth, async (req, res) => {
  if (!consumeAiQuota(req.user.id)) {
    return res.status(429).json({ error: 'AI usage limit reached. Try again in a minute.', code: 'AI_RATE_LIMITED' });
  }
  const topic = String(req.body.topic || '').trim().slice(0, AI_MAX_MESSAGE_CHARS);
  const lang = topic ? detectLanguage(topic) : req.body.lang === 'bn' ? 'bn' : 'en';
  const offline = {
    bn: 'একবারের রক্তদানে তিনজন পর্যন্ত মানুষের জীবন বাঁচতে পারে। আপনার ছোট্ট একটি উদ্যোগ কারও জন্য নতুন জীবনের সুযোগ হয়ে উঠতে পারে। আজই ডোনার হিসেবে নিবন্ধন করুন। #রক্তদান',
    en: 'One donation can help save up to three lives. A small act of kindness from you can give someone a second chance. Register as a donor today. #DonateBlood',
  }[lang];
  if (!gemini) return res.json({ text: offline, source: 'offline', warning: 'Gemini API key is not configured; this is offline guidance.' });
  try {
    const response = await gemini.models.generateContent({
      model: MODEL,
      contents: [{ role: 'user', parts: [{ text: topic || 'Why donating blood matters' }] }],
      config: {
        systemInstruction: `Write one short, warm social-media post (max 60 words) encouraging voluntary blood donation in Bangladesh. No medical claims or advice. Write it in ${lang === 'bn' ? 'correct, natural Bangla (Bangla script)' : 'English'}. Reply with the post text only.`,
        temperature: 0.5,
        maxOutputTokens: 160,
      },
    });
    const text = responseText(response) || '';
    res.json({
      text: text || offline,
      source: text ? 'gemini' : 'offline',
      ...(text ? {} : { warning: 'LLM returned no content; this is offline guidance.' }),
    });
  } catch (e) {
    console.warn('Gemini awareness API failed:', e.message);
    res.json({ text: offline, source: 'offline', warning: 'LLM unavailable; this is offline guidance.' });
  }
});

module.exports = {
  flag: 'aiAssistant',
  path: 'ai',
  router,
  detectLanguage,
  offlineReply,
  fallbackSuggestions,
  normalizeSuggestions,
  extractBloodGroup,
  extractDistrict,
  findDonorsForMessage,
};
