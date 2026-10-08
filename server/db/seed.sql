-- Static demo content (users and donors are created by db/seed.js)
DELETE FROM awareness_content;
INSERT INTO awareness_content (kind,title,title_bn,body,body_bn,youtube_id) VALUES
('video','Why should you donate blood?','কেন রক্ত দেবেন?',NULL,NULL,'CkW7SDM4xEo'),
('video','What happens during a blood donation?','রক্তদানের সময় কী হয়?',NULL,NULL,'ZhR3vrDtBZ4'),
('article','Donate blood, save lives','রক্ত দিন, জীবন বাঁচান','One donation can help save up to three lives. Collection takes about 10 minutes, plus a short rest afterwards.','একবারের রক্তদানে তিনজন পর্যন্ত মানুষের জীবন বাঁচতে পারে। রক্ত সংগ্রহে প্রায় ১০ মিনিট লাগে, এরপর অল্প সময় বিশ্রাম নিতে হয়।',NULL),
('faq','Who can donate?','কে রক্ত দিতে পারবেন?','Eligibility is decided by trained staff at your hospital or blood bank after a short health check. This app does not decide medical eligibility.','হাসপাতাল বা ব্লাড ব্যাংকের প্রশিক্ষিত কর্মীরা সংক্ষিপ্ত স্বাস্থ্য পরীক্ষার পর যোগ্যতা নির্ধারণ করেন। এই অ্যাপ চিকিৎসাগত যোগ্যতা নির্ধারণ করে না।',NULL),
('faq','How often can I donate?','কত দিন পর পর রক্ত দেওয়া যায়?','The interval depends on local medical guidance. The app shows a reference review date only; confirm with your blood bank.','এটি স্থানীয় চিকিৎসা নির্দেশনার ওপর নির্ভর করে। অ্যাপটি শুধু একটি রেফারেন্স তারিখ দেখায়; নিশ্চিত হতে আপনার ব্লাড ব্যাংকের সাথে কথা বলুন।',NULL),
('faq','Is this app a medical service?','এই অ্যাপ কি চিকিৎসা সেবা?','No. Blood Donor Connect only helps volunteers and requesters find each other. It never gives medical advice.','না। ব্লাড ডোনার কানেক্ট শুধু স্বেচ্ছাসেবী রক্তদাতা ও অনুরোধকারীদের একে অপরকে খুঁজে পেতে সাহায্য করে। এটি কোনো চিকিৎসা পরামর্শ দেয় না।',NULL);
