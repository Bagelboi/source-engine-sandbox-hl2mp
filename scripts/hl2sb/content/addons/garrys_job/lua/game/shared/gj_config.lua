-- Garry's Job: everything that can be tuned. Both sides load this file, so it
-- must never hold an API key (keys go in addons/garrys_job/garrys_job_keys.cfg).

GJ_CONFIG = {
  -- the helper of bridge/start_bridge.cmd; the port must match bridge_config.json
  bridge = { url = "http://localhost:5005", header = "X-GJ-Bridge" },

  llm = {
    provider = "openai",            -- "openai" or "deepinfra", also set in the menu
    timeout = 45,
    transcript_chars = 6000,        -- how much of the conversation is sent
    providers = {
      openai = {
        url = "https://api.openai.com/v1/chat/completions",
        model = "gpt-6-luna",
        token_field = "max_completion_tokens",
        max_tokens = 500,
        json_mode = true,
        extra = { reasoning_effort = "none" },
      },
      deepinfra = {
        url = "https://api.deepinfra.com/v1/openai/chat/completions",
        model = "meta-llama/Llama-3.3-70B-Instruct-Turbo",
        token_field = "max_tokens",
        max_tokens = 500,
        json_mode = true,
        extra = { temperature = 0.8 },
      },
    },
  },

  interview = {
    min_interviewers = 2,
    max_interviewers = 3,
    max_questions = 8,              -- the answer to the last one ends it
  },

  npc = {
    -- voice: which of the five voices of bridge_config.json speaks for the model
    models = {
      { model = "models/humans/group01/male_07.mdl",   voice = 1 },
      { model = "models/humans/group01/female_01.mdl", voice = 2 },
      { model = "models/breen.mdl",                    voice = 3 },
      { model = "models/humans/group01/male_02.mdl",   voice = 4 },
      { model = "models/humans/group01/female_02.mdl", voice = 5 },
    },
    names = { "Alex", "Sam", "Morgan", "Jordan", "Casey", "Robin", "Taylor", "Jamie" },

    walk_speed = 60,                -- used when the sequence does not say
    wander_radius = 200,
    seek_seat_radius = 600,
    step_height = 18,
    max_drop = 32,

    -- tried in this order, the ones a model lacks are skipped
    sequences = {
      idle     = { "LineIdle01", "idle_subtle", "idle01" },
      walk     = { "walk_all" },
      sit_in   = { "Idle_to_Sit_Chair" },
      sit      = { "Sit_Chair", "sitchair1", "sitposture01", "silo_sit", "sitpose" },
      stand_up = { "Sit_Chair_to_Idle" },
    },

    -- layer 1. A seated NPC only uses names that begin with g_, hg_ or b_
    gestures = {
      handshake  = { "Handshake_Alyx_Female", "give", "g_present", "G_righthandmotion", "B_g_wave" },
      nod        = { "hg_nod_yes", "B_hg_tiltroll" },
      shake_head = { "hg_nod_no", "hg_headshake", "B_hg_hshake" },
      wave       = { "g_wave", "B_g_wave", "Wave" },
      shrug      = { "G_shrug", "g_openarms" },
      explain    = { "G_righthandroll", "G_puncuate", "g_openarms" },
      point      = { "g_point", "G_righthandpoint" },
      thumbs_up  = { "g_thumbsup", "g_clap" },
    },

    -- the lips: flex controller = weight at the loudest point
    mouth = {
      flexes = {
        jaw_drop = 0.8, left_part = 1, right_part = 1,
        left_mouth_drop = 0.6, right_mouth_drop = 0.6,
      },
      gain = 1.2,
      smoothing = 0.55,             -- 0..1, how far the mouth moves towards the loudness each step
      steps = 25,                   -- loudness values per second of audio
    },

    emotions = {
      neutral   = {},
      happy     = { smile = 0.8, left_corner_puller = 0.6, right_corner_puller = 0.6 },
      sad       = { left_corner_depressor = 0.8, right_corner_depressor = 0.8,
                    left_inner_raiser = 0.8, right_inner_raiser = 0.8 },
      angry     = { left_lowerer = 0.9, right_lowerer = 0.9, presser = 0.3 },
      surprised = { left_inner_raiser = 0.9, right_inner_raiser = 0.9,
                    left_outer_raiser = 0.9, right_outer_raiser = 0.9 },
      skeptical = { left_outer_raiser = 0.9, right_lowerer = 0.6, presser = 0.2 },
    },

    personalities = {
      { name = "The Mentor", emotion = "happy",
        traits = "warm, patient, encouraging; asks follow-up questions that help the candidate show what they know" },
      { name = "The Skeptic", emotion = "skeptical",
        traits = "doubts every claim, asks for evidence, numbers and the candidate's own part in the work" },
      { name = "The Engineer", emotion = "neutral",
        traits = "precise and literal, goes deep into technical detail, edge cases and trade-offs" },
      { name = "The Executive", emotion = "neutral",
        traits = "brisk, short of time, cares about impact, priorities and why the candidate wants this job" },
      { name = "The Wildcard", emotion = "surprised",
        traits = "cheerful and unpredictable, poses odd hypotheticals to see how the candidate thinks" },
    },
  },

  seat = {
    models = {
      "models/props_combine/breenchair.mdl",
      "models/props_c17/chair_office01a.mdl",
      "models/props_c17/chair02a.mdl",
    },
    yaw = 0,                -- turn the sitter against the chair's own angle
    npc_forward = 16,       -- the sitting sequences reach back from where they stand
    approach = 34,          -- where an NPC walks to before sitting down
    eye_height = 46,        -- a seated player's eyes above the floor
    player_view_yaw = 90,   -- "straight ahead" inside the invisible pod
    pod_model = "models/vehicles/prisoner_pod_inner.mdl",
    pod_script = "scripts/vehicles/prisoner_pod.txt",
  },

  computer = {
    models = { "models/props_lab/monitor02.mdl", "models/props_lab/monitor01a.mdl" },
    reach = 100,
  },

  limits = { document = 20000, history = 30, transcript = 12000, code = 20000 },
}
