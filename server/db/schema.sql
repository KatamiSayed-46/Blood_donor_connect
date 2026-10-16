-- Blood Donor Connect schema (MySQL 8)
SET FOREIGN_KEY_CHECKS = 0;

CREATE TABLE IF NOT EXISTS users (
  user_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  username VARCHAR(40) NOT NULL UNIQUE,
  email VARCHAR(150) NOT NULL UNIQUE,
  phone VARCHAR(20) NOT NULL UNIQUE,
  password_hash VARCHAR(100) NOT NULL,
  role ENUM('user','admin') NOT NULL DEFAULT 'user',
  profile_image VARCHAR(300) NULL,
  email_verified TINYINT(1) NOT NULL DEFAULT 0,
  phone_verified TINYINT(1) NOT NULL DEFAULT 0,
  is_suspended TINYINT(1) NOT NULL DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS otp_codes (
  otp_id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT NOT NULL,
  channel ENUM('email','phone','reset','login') NOT NULL,
  code VARCHAR(10) NULL, -- legacy; codes are stored only as code_hash
  code_hash CHAR(64) NULL,
  attempts TINYINT NOT NULL DEFAULT 0,
  expires_at DATETIME NOT NULL,
  used TINYINT(1) NOT NULL DEFAULT 0,
  locked_at DATETIME NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
  INDEX idx_otp (user_id, channel, created_at)
);

CREATE TABLE IF NOT EXISTS donor_profiles (
  donor_id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT NOT NULL UNIQUE,
  blood_group ENUM('A+','A-','B+','B-','AB+','AB-','O+','O-') NOT NULL,
  date_of_birth DATE NULL,
  gender ENUM('male','female','other') NULL,
  district VARCHAR(60) NOT NULL,
  area VARCHAR(80) NULL,
  address VARCHAR(255) NULL,
  latitude DECIMAL(9,6) NULL,
  longitude DECIMAL(9,6) NULL,
  last_donation_date DATE NULL,
  is_available TINYINT(1) NOT NULL DEFAULT 1,
  is_rare_network TINYINT(1) NOT NULL DEFAULT 0,
  usual_active_hour TINYINT NULL,
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
  INDEX idx_donor_search (blood_group, district, is_available)
);

CREATE TABLE IF NOT EXISTS donation_history (
  donation_id INT AUTO_INCREMENT PRIMARY KEY,
  donor_id INT NOT NULL,
  request_id INT NULL,
  donated_on DATE NOT NULL,
  hospital VARCHAR(150) NULL,
  reported_by INT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (donor_id) REFERENCES donor_profiles(donor_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS blood_requests (
  request_id INT AUTO_INCREMENT PRIMARY KEY,
  requester_id INT NOT NULL,
  patient_name VARCHAR(100) NOT NULL,
  blood_group ENUM('A+','A-','B+','B-','AB+','AB-','O+','O-') NOT NULL,
  units INT NOT NULL DEFAULT 1,
  hospital VARCHAR(150) NOT NULL,
  district VARCHAR(60) NOT NULL,
  latitude DECIMAL(9,6) NULL,
  longitude DECIMAL(9,6) NULL,
  required_at DATETIME NOT NULL,
  urgency ENUM('normal','urgent','critical') NOT NULL DEFAULT 'normal',
  details TEXT NULL,
  attachment_url VARCHAR(300) NULL,
  contact_phone VARCHAR(20) NULL,
  status ENUM('OPEN','MATCHING','DONOR_ACCEPTED','DONOR_ON_WAY','DONATION_COMPLETED','REQUEST_COMPLETED','CANCELLED') NOT NULL DEFAULT 'OPEN',
  verification ENUM('unverified','verified') NOT NULL DEFAULT 'unverified',
  is_possible_duplicate TINYINT(1) NOT NULL DEFAULT 0,
  units_secured INT NOT NULL DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (requester_id) REFERENCES users(user_id) ON DELETE CASCADE,
  INDEX idx_req_list (status, blood_group, district)
);

CREATE TABLE IF NOT EXISTS request_status_history (
  history_id INT AUTO_INCREMENT PRIMARY KEY,
  request_id INT NOT NULL,
  status VARCHAR(30) NOT NULL,
  changed_by INT NULL,
  changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (request_id) REFERENCES blood_requests(request_id) ON DELETE CASCADE
);

-- One row per donor notified/responding to a request (emergency chain groups)
CREATE TABLE IF NOT EXISTS request_matches (
  match_id INT AUTO_INCREMENT PRIMARY KEY,
  request_id INT NOT NULL,
  donor_id INT NOT NULL,
  group_no INT NOT NULL DEFAULT 1,
  score DECIMAL(5,2) NULL,
  eta_minutes INT NULL,
  notified_at DATETIME NULL,
  responded_at DATETIME NULL,
  response ENUM('pending','accepted','declined','skipped') NOT NULL DEFAULT 'pending',
  UNIQUE KEY uq_req_donor (request_id, donor_id),
  FOREIGN KEY (request_id) REFERENCES blood_requests(request_id) ON DELETE CASCADE,
  FOREIGN KEY (donor_id) REFERENCES donor_profiles(donor_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS squads (
  squad_id INT AUTO_INCREMENT PRIMARY KEY,
  request_id INT NOT NULL,
  name VARCHAR(100) NOT NULL,
  created_by INT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (request_id) REFERENCES blood_requests(request_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS squad_members (
  squad_id INT NOT NULL,
  user_id INT NOT NULL,
  role ENUM('donor','volunteer') NOT NULL DEFAULT 'donor',
  joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (squad_id, user_id),
  FOREIGN KEY (squad_id) REFERENCES squads(squad_id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS messages (
  message_id INT AUTO_INCREMENT PRIMARY KEY,
  request_id INT NULL,
  sender_id INT NOT NULL,
  receiver_id INT NOT NULL,
  body TEXT NOT NULL,
  status ENUM('sent','delivered','read') NOT NULL DEFAULT 'sent',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (sender_id) REFERENCES users(user_id) ON DELETE CASCADE,
  FOREIGN KEY (receiver_id) REFERENCES users(user_id) ON DELETE CASCADE,
  INDEX idx_chat (sender_id, receiver_id, created_at)
);

CREATE TABLE IF NOT EXISTS notifications (
  notification_id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT NOT NULL,
  type VARCHAR(40) NOT NULL,
  priority ENUM('normal','urgent','critical') NOT NULL DEFAULT 'normal',
  title VARCHAR(150) NOT NULL,
  title_bn VARCHAR(200) NULL,
  body VARCHAR(400) NULL,
  body_bn VARCHAR(500) NULL,
  ref_id INT NULL,
  channel ENUM('app','email','sms') NOT NULL DEFAULT 'app',
  is_read TINYINT(1) NOT NULL DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
  INDEX idx_notif (user_id, is_read, created_at)
);

CREATE TABLE IF NOT EXISTS device_tokens (
  user_id INT NOT NULL,
  token VARCHAR(300) NOT NULL,
  PRIMARY KEY (user_id, token),
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS posts (
  post_id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT NOT NULL,
  body TEXT NOT NULL,
  image_url VARCHAR(300) NULL,
  is_removed TINYINT(1) NOT NULL DEFAULT 0,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
  INDEX idx_posts (is_removed, created_at)
);

CREATE TABLE IF NOT EXISTS post_reactions (
  post_id INT NOT NULL,
  user_id INT NOT NULL,
  reaction ENUM('like','dislike') NOT NULL,
  PRIMARY KEY (post_id, user_id),
  FOREIGN KEY (post_id) REFERENCES posts(post_id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS comments (
  comment_id INT AUTO_INCREMENT PRIMARY KEY,
  post_id INT NOT NULL,
  user_id INT NOT NULL,
  body VARCHAR(1000) NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  edited_at DATETIME NULL,
  FOREIGN KEY (post_id) REFERENCES posts(post_id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE,
  INDEX idx_comments (post_id, created_at)
);

-- target_type: donor (user_id), post (post_id) or app (target_id = 0)
CREATE TABLE IF NOT EXISTS ratings (
  rating_id INT AUTO_INCREMENT PRIMARY KEY,
  rater_id INT NOT NULL,
  target_type ENUM('donor','post','app') NOT NULL,
  target_id INT NOT NULL DEFAULT 0,
  stars TINYINT NOT NULL,
  feedback VARCHAR(500) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_rating (rater_id, target_type, target_id),
  FOREIGN KEY (rater_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS reports (
  report_id INT AUTO_INCREMENT PRIMARY KEY,
  reporter_id INT NOT NULL,
  target_type ENUM('request','user','post') NOT NULL,
  target_id INT NOT NULL,
  reason VARCHAR(300) NOT NULL,
  status ENUM('open','resolved','dismissed') NOT NULL DEFAULT 'open',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (reporter_id) REFERENCES users(user_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS awareness_content (
  content_id INT AUTO_INCREMENT PRIMARY KEY,
  kind ENUM('video','article','faq') NOT NULL,
  title VARCHAR(150) NOT NULL,
  title_bn VARCHAR(200) NULL,
  body TEXT NULL,
  body_bn TEXT NULL,
  youtube_id VARCHAR(20) NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

SET FOREIGN_KEY_CHECKS = 1;
