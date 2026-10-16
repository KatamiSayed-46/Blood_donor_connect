const { AppError } = require('./errors');

// OTP delivery.
//   Email: set SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS (and optionally SMTP_FROM, SMTP_SECURE=true).
//   SMS:   set SMS_API_URL to your gateway URL with {to} and {message} placeholders, e.g.
//          http://bulksmsbd.net/api/smsapi?api_key=KEY&type=text&senderid=ID&number={to}&message={message}
// Without these, MOCK_DELIVERY=true (default) returns the code to the app for demos instead of sending it.
// Codes are never written to logs.

let transporter;
function mailer() {
  if (!transporter) {
    const nodemailer = require('nodemailer');
    transporter = nodemailer.createTransport({
      host: process.env.SMTP_HOST,
      port: Number(process.env.SMTP_PORT || 587),
      secure: process.env.SMTP_SECURE === 'true',
      auth: process.env.SMTP_USER ? { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS } : undefined,
    });
  }
  return transporter;
}

const PURPOSE = {
  email: ['verify your email', 'ইমেইল যাচাই'],
  phone: ['verify your phone', 'ফোন যাচাই'],
  reset: ['reset your password', 'পাসওয়ার্ড রিসেট'],
  login: ['log in', 'লগ ইন'],
};
const bnDigits = (s) => String(s).replace(/\d/g, (d) => '০১২৩৪৫৬৭৮৯'[d]);

function emailText(code, purpose, minutes) {
  const [en, bn] = PURPOSE[purpose] || PURPOSE.email;
  return [
    `Your Blood Donor Connect code to ${en} is ${code}.`,
    `It expires in ${minutes} minutes and can be used once. Never share it with anyone.`,
    '',
    `${bn}-এর জন্য আপনার ব্লাড ডোনার কানেক্ট কোড: ${code}`,
    `কোডটি ${bnDigits(minutes)} মিনিটের মধ্যে একবারই ব্যবহার করা যাবে। কারও সাথে শেয়ার করবেন না।`,
  ].join('\n');
}

const configured = (via) => (via === 'sms' ? !!process.env.SMS_API_URL : !!process.env.SMTP_HOST);

/** Sends [code]. Returns { mock: true } when no provider is configured and demo mode is on. */
async function deliver(via, to, code, purpose, minutes) {
  if (configured(via)) {
    try {
      if (via === 'sms') {
        const message = `Blood Donor Connect code: ${code}. Valid ${minutes} min. Do not share it.`;
        const url = process.env.SMS_API_URL.replace('{to}', encodeURIComponent(to)).replace(
          '{message}',
          encodeURIComponent(message)
        );
        const r = await fetch(url, { method: process.env.SMS_API_METHOD || 'GET' });
        if (!r.ok) throw new Error(`SMS gateway returned ${r.status}`);
      } else {
        await mailer().sendMail({
          from: process.env.SMTP_FROM || process.env.SMTP_USER,
          to,
          subject: `Blood Donor Connect code: ${code}`,
          text: emailText(code, purpose, minutes),
        });
      }
      return { mock: false };
    } catch (e) {
      console.error(`[otp] ${via} delivery failed: ${e.message}`);
      throw new AppError('Could not send the code. Please try again.', 502);
    }
  }
  if (process.env.MOCK_DELIVERY !== 'false') return { mock: true };
  throw new AppError('Code delivery is not configured', 503);
}

module.exports = { deliver };
