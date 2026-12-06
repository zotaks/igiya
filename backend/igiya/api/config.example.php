<?php
// iGiya â€” example database settings.
// Adjust these values for your local XAMPP installation.
const DB_HOST = '127.0.0.1';
const DB_PORT = 3306;
const DB_NAME = 'igiya';
const DB_USER = 'root';
const DB_PASS = '';

// API access settings.
const ALLOWED_ORIGIN = '*';
const TEACHER_KEY = '';

// ---------------------------------------------------------------------------
// TEACHER DASHBOARD LOGIN
// Change the example administrator name and passkey before deployment.
// ---------------------------------------------------------------------------
const ADMIN_NAME = 'Your Teacher Name';
const ADMIN_PASSKEY = 'CHANGE_THIS_BEFORE_USE';
const PASSKEY_MIN_LENGTH = 6;
const ADMIN_SESSION_HOURS = 12;

// ---------------------------------------------------------------------------
// SECURITY
// ---------------------------------------------------------------------------
const ADMIN_IDLE_MINUTES = 30;
const MAX_ADMIN_TRIES = 5;
const LOCK_MINUTES = 15;
const MAX_LOGINS_PER_MINUTE = 20;
const ONLINE_SECONDS = 120;

// ---------------------------------------------------------------------------
// AI SERVICE
// ---------------------------------------------------------------------------
const AI_SERVICE_URL = 'http://127.0.0.1:8765';
const AI_PASS_SCORE = 75;
const AI_TIMEOUT = 60;
const AI_PHRASES = ['maabig ya agew', 'maong', 'sige ni'];

// ---------------------------------------------------------------------------
// LEVELS & QUESTS
// ---------------------------------------------------------------------------
const DEFAULT_LOCK_LEVELS = true;
const DEFAULT_PASS_RATE = 75;
const QUIZ_QUESTIONS = ['easy' => 5, 'medium' => 8, 'hard' => 10];

// ---------------------------------------------------------------------------
// VOICE CALIBRATION
// ---------------------------------------------------------------------------
const DEFAULT_DEVICE_MATCH = 70;
const DEFAULT_VOICE_SPEED = 1.0;
const DEFAULT_SLOW_SPEED = 0.75;
const DEFAULT_VOICE_NOISE = 0.55;
const DEFAULT_VOICE_RHYTHM = 0.65;
const DEFAULT_SYLLABLE_RATE = 3.0;
const DEFAULT_TEACHER_VOICE = 0;
const DEFAULT_WOMAN_VOICE = 1;
