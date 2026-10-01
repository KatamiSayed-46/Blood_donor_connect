const express = require('express');
const { requireAuth } = require('../../core/auth');

const router = express.Router();

const SYSTEM = `You are the assistant inside "Blood Donor Connect", an app that connects blood donors and requesters in Bangladesh.
Help users use the app: creating a blood request (blood group, units, hospital, date/time, urgency), searching donors, accepting requests, the emergency donor chain, verified requests, squads, and the community feed.
You may share general, widely known blood-donation information. You must NOT give medical advice, diagnose, or decide anyone's donation eligibility: tell them to ask a doctor, hospital or blood bank. Keep answers short (under 120 words), friendly, and practical. Reply in the user's language (English or Bangla).`;

// Offline fallback so the demo works without an API key
function fallback(msg) {
  const m = msg.toLowerCase();
  if (/(o\+|a\+|b\+|ab\+|o-|a-|b-|ab-).*(donor|find|need)|find.*donor|need.*blood/.test(m))
    return 'Create a blood request (Requests > New), choose the blood group, hospital and time. Then open Find Donors to search nearby available donors, or mark it urgent to start the Emergency Donor Chain.';
  if (/eligib|can i donate|safe|medical|disease|medicine/.test(m))
    return 'I cannot decide medical eligibility. Please check with a doctor or your blood bank. The app only tracks your last donation date and shows a reference review date.';
  if (/verify|verified|fake/.test(m))
    return 'A request shows Verified when the requester has a verified phone and adds hospital contact or a supporting document. Admins can also verify requests. Report suspicious requests from the request page.';
  if (/emergency|chain|urgent/.test(m))
    return 'For urgent requests the app contacts the best 5 donors first, waits 10 minutes, then the next group if nobody responds, and stops as soon as enough donors accept.';
  return 'I can help with creating requests, finding donors, the emergency chain and verification. For medical questions about donating, please ask a doctor or blood bank.';
}

router.post('/chat', requireAuth, async (req, res) => {
  const messages = Array.isArray(req.body.messages) ? req.body.messages.slice(-10) : [{ role: 'user', content: String(req.body.message || '') }];
  const last = messages[messages.length - 1]?.content || '';
  if (!last.trim()) return res.status(400).json({ error: 'Message required' });
  const key = process.env.LLM_API_KEY;
  if (!key) return res.json({ reply: fallback(last), source: 'offline' });
  try {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'x-api-key': key, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
      body: JSON.stringify({ model: process.env.LLM_MODEL || 'claude-haiku-4-5-20251001', max_tokens: 400, system: SYSTEM, messages: messages.map((m) => ({ role: m.role === 'assistant' ? 'assistant' : 'user', content: String(m.content) })) }),
    });
    const j = await r.json();
    if (!r.ok) throw new Error(JSON.stringify(j));
    res.json({ reply: j.content?.[0]?.text || fallback(last), source: 'llm' });
  } catch (e) {
    console.warn('LLM failed, using fallback:', e.message);
    res.json({ reply: fallback(last), source: 'offline' });
  }
});

// Generate awareness post text for the community feed
router.post('/awareness-post', requireAuth, async (req, res) => {
  const topic = String(req.body.topic || 'why donating blood matters');
  const key = process.env.LLM_API_KEY;
  const fb = `Every donation can help save up to three lives. ${topic.charAt(0).toUpperCase() + topic.slice(1)}: one small act of kindness can mean a second chance for someone. Register as a donor today. #DonateBlood`;
  if (!key) return res.json({ text: fb, source: 'offline' });
  try {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'x-api-key': key, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
      body: JSON.stringify({ model: process.env.LLM_MODEL || 'claude-haiku-4-5-20251001', max_tokens: 250, system: 'Write a short, warm social-media post (max 60 words) promoting voluntary blood donation. No medical claims or advice.', messages: [{ role: 'user', content: topic }] }),
    });
    const j = await r.json();
    res.json({ text: j.content?.[0]?.text || fb, source: 'llm' });
  } catch {
    res.json({ text: fb, source: 'offline' });
  }
});

module.exports = { flag: 'aiAssistant', path: 'ai', router };
