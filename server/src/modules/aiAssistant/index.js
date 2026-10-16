const express = require('express');
const { Anthropic } = require('@anthropic-ai/sdk');
const { requireAuth } = require('../../core/auth');

const router = express.Router();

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

// ---- Claude (optional) -----------------------------------------------------------------
// Set LLM_API_KEY (or ANTHROPIC_API_KEY) to use Claude; LLM_MODEL overrides the model.
const apiKey = process.env.LLM_API_KEY || process.env.ANTHROPIC_API_KEY;
const client = apiKey ? new Anthropic({ apiKey }) : null;
const MODEL = process.env.LLM_MODEL || 'claude-opus-5-5';

const SYSTEM = `You are the assistant inside "Blood Donor Connect", an app in Bangladesh that connects voluntary blood donors with people who need blood.

Focus on blood donation, donor eligibility in general terms, blood requests, and how to use the app: creating a request (blood group, units, hospital, district, date/time, urgency), searching donors, accepting requests, the emergency donor chain (best 5 donors first, next group after 10 minutes), verified requests, emergency squads, the Learn section and the community feed.

Medical caution: share only general, widely accepted information. Never diagnose, never prescribe, and never decide whether a specific person can donate; tell them to consult a doctor or their blood bank, which makes the final decision. In an emergency, tell them to contact the hospital directly.

Language: reply in the language of the user's latest message. If it is in Bangla script, reply in Bangla. If it is in English, reply in English. If it is Bangla written in English letters (Banglish) or a mix of Bangla and English, reply in Bangla using Bangla script. Bangla replies must use correct, natural, standard Bangla grammar and spelling.

Style: friendly and practical, under 120 words, plain text without Markdown headings.`;

async function askClaude(messages, lang) {
  const response = await client.beta.messages.create({
    model: MODEL,
    max_tokens: 16000,
    betas: ['server-side-fallback-2026-07-01'],
    fallbacks: 'default',
    output_config: { effort: 'low' }, // short chat answers
    system: SYSTEM,
    messages: [
      ...messages,
      { role: 'system', content: `Reply in ${lang === 'bn' ? 'Bangla (Bangla script)' : 'English'}.` },
    ],
  });
  if (response.stop_reason === 'refusal') return null;
  const text = response.content
    .filter((b) => b.type === 'text')
    .map((b) => b.text)
    .join('')
    .trim();
  return text || null;
}

router.post('/chat', requireAuth, async (req, res) => {
  const history = Array.isArray(req.body.messages)
    ? req.body.messages.slice(-10)
    : [{ role: 'user', content: String(req.body.message || '') }];
  const messages = history
    .map((m) => ({ role: m.role === 'assistant' ? 'assistant' : 'user', content: String(m.content || '').trim() }))
    .filter((m) => m.content);
  while (messages.length && messages[0].role !== 'user') messages.shift();
  const last = [...messages].reverse().find((m) => m.role === 'user')?.content || '';
  if (!last) return res.status(400).json({ error: 'Message required' });

  const lang = detectLanguage(last);
  if (client) {
    try {
      const reply = await askClaude(messages, lang);
      if (reply) return res.json({ reply, lang, source: 'llm' });
    } catch (e) {
      console.warn('Assistant API failed, using offline answers:', e.message);
    }
  }
  res.json({ reply: offlineReply(last, lang), lang, source: 'offline' });
});

// Short awareness post for the community feed
router.post('/awareness-post', requireAuth, async (req, res) => {
  const topic = String(req.body.topic || '').trim();
  const lang = topic ? detectLanguage(topic) : req.body.lang === 'bn' ? 'bn' : 'en';
  const offline = {
    bn: 'একবারের রক্তদানে তিনজন পর্যন্ত মানুষের জীবন বাঁচতে পারে। আপনার ছোট্ট একটি উদ্যোগ কারও জন্য নতুন জীবনের সুযোগ হয়ে উঠতে পারে। আজই ডোনার হিসেবে নিবন্ধন করুন। #রক্তদান',
    en: 'One donation can help save up to three lives. A small act of kindness from you can give someone a second chance. Register as a donor today. #DonateBlood',
  }[lang];
  if (!client) return res.json({ text: offline, source: 'offline' });
  try {
    const response = await client.beta.messages.create({
      model: MODEL,
      max_tokens: 16000,
      betas: ['server-side-fallback-2026-07-01'],
      fallbacks: 'default',
      output_config: { effort: 'low' },
      system: `Write one short, warm social-media post (max 60 words) encouraging voluntary blood donation in Bangladesh. No medical claims or advice. Write it in ${lang === 'bn' ? 'correct, natural Bangla (Bangla script)' : 'English'}. Reply with the post text only.`,
      messages: [{ role: 'user', content: topic || 'Why donating blood matters' }],
    });
    const text =
      response.stop_reason === 'refusal'
        ? ''
        : response.content
            .filter((b) => b.type === 'text')
            .map((b) => b.text)
            .join('')
            .trim();
    res.json({ text: text || offline, source: text ? 'llm' : 'offline' });
  } catch (e) {
    console.warn('Awareness post API failed:', e.message);
    res.json({ text: offline, source: 'offline' });
  }
});

module.exports = { flag: 'aiAssistant', path: 'ai', router, detectLanguage, offlineReply };
