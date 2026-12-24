window.STORY = {
  "name": "José Alberto Buendía",
  "title": "José Alberto Buendía, industrial engineer",
  "hint": "Scroll, or press ↓",
  "placeholder": "Placeholder",
  "intro": {
    "line": "From circuits to AI",
    "picture": "board",
    "word": "JOSÉ"
  },
  "page": {
    "filter": { "raw": "Noise", "clean": "Signal", "hint": "Move the filter" },
    "unfold": "Keep scrolling and the trace unfolds.",
    "terrain": "A real scalogram of this rhythm, from the MIT-BIH AF Database. Time runs across, frequency into the depth, strength is the height. Drag to turn it.",
    "fakes": "Teaching a network to invent heartbeats",
    "trial": "Did the invented ones help?",
    "difference": "Best simple baseline",
    "circle": "Turn the point: a circle becomes a sine.",
    "colours": "Colours",
    "copy": "Copy the address",
    "copied": "Copied",
    "world": "See it in 3D"
  },
  "opening": {
    "rail": "Opening",
    "line": "Industrial engineer specialised in electronics, applying signal processing and machine learning to medical devices, and AI agents to everyday work.",
    "degree": "Industrial Technologies Engineering, Electronics. ICAI, Madrid.",
    "livedTitle": "Lived in",
    "lived": [
      {
        "place": "Basel",
        "value": "8",
        "unit": "years",
        "caption": "Switzerland",
        "lat": 47.56,
        "lon": 7.59
      },
      {
        "place": "Brussels",
        "value": "3",
        "unit": "years",
        "caption": "Belgium",
        "lat": 50.85,
        "lon": 4.35
      },
      {
        "place": "Madrid",
        "value": "ICAI",
        "caption": "University",
        "lat": 40.42,
        "lon": -3.7
      }
    ],
    "languagesTitle": "Languages",
    "languages": [
      {
        "code": "ES",
        "name": "Spanish",
        "level": "Native"
      },
      {
        "code": "EN",
        "name": "English",
        "level": "Native"
      },
      {
        "code": "FR",
        "name": "French",
        "level": "B2"
      },
      {
        "code": "DE",
        "name": "German",
        "level": "C1"
      }
    ],
    "mapNote": "Hover a city.",
    "layers": [
      { "title": "Electronics", "chapter": "icai" },
      { "title": "Signals", "chapter": "thesis" },
      { "title": "AI", "chapter": "desk" }
    ]
  },
  "thesis": {
    "rail": "Thesis",
    "headline": "I taught a computer to spot an irregular heartbeat.",
    "context": "Bachelor’s thesis, done at IIT. The detector works, about 86% accurate on unseen patients; the synthetic heartbeats did not make it better.",
    "strip": {
      "normal": "Normal rhythm",
      "af": "Atrial fibrillation",
      "normalNote": "Even beats, each with a P wave before the spike.",
      "afNote": "Uneven beats, no P wave, a restless baseline.",
      "disclaimer": "Illustrative trace drawn by this app. Not patient data.",
      "peek": "Underneath: a real scalogram of this rhythm, from the thesis."
    },
    "resultTitle": "Result",
    "figures": [
      {
        "value": "≈86",
        "unit": "%",
        "caption": "Accuracy on\nunseen patients"
      },
      {
        "value": "9",
        "unit": "/10",
        "caption": "Thesis\ngrade"
      }
    ],
    "finding": "The synthetic data gave no detectable gain. The classifier works; the generated heartbeats did not make it better. That is the result.",
    "repoLabel": "Open the repo",
    "repoUrl": "https://github.com/buendjo777/ecg-timescale-gan",
    "stations": [
      {
        "kind": "signal",
        "title": "ECG",
        "detail": "Ten-second windows, normal or in atrial fibrillation."
      },
      {
        "kind": "transform",
        "title": "Wavelet transform",
        "detail": "Each window becomes an invertible Morlet scalogram."
      },
      {
        "kind": "generator",
        "title": "WGAN-GP",
        "detail": "A Wasserstein GAN learns to generate new scalograms."
      },
      {
        "kind": "classifier",
        "title": "CNN",
        "detail": "EfficientNet-B0, fine-tuned to tell atrial fibrillation from normal rhythm."
      }
    ],
    "transform": {
      "left": "Normal rhythm",
      "right": "Atrial fibrillation",
      "hint": "Drag the line to compare two real windows.",
      "caption": "Real scalograms from the MIT-BIH AF Database. Time runs left to right, ten seconds; low frequencies at the top. Each spike is a heartbeat: evenly spaced, or not.",
      "figures": [
        {
          "value": "0.9976",
          "caption": "Correlation after\nthe round trip"
        },
        {
          "value": "83 150",
          "caption": "Windows from\n23 records"
        }
      ],
      "images": [
        "scalogram-normal",
        "scalogram-afib"
      ]
    },
    "generator": {
      "epochs": [
        {
          "label": "Epoch 0",
          "file": "gan-0000"
        },
        {
          "label": "100",
          "file": "gan-0100"
        },
        {
          "label": "500",
          "file": "gan-0500"
        },
        {
          "label": "1000",
          "file": "gan-1000"
        }
      ],
      "play": "Play",
      "hint": "Drag through training.",
      "caption": "The generator’s own output on the same noise as training goes on, real and imaginary parts. Figures saved by the training run.",
      "finding": "It learned scalogram-like texture, not valid transforms. Inverted and transformed again, real windows agree with themselves at 0.9986; generated ones at 0.9439.",
      "figures": [
        {
          "value": "10.68",
          "unit": "×",
          "caption": "Further from real data\nthan real patients are\nfrom each other"
        }
      ]
    },
    "classifier": {
      "real": "Real data only",
      "synthetic": "With synthetic data",
      "metrics": [
        {
          "name": "Accuracy",
          "real": 0.854,
          "synthetic": 0.84
        },
        {
          "name": "Sensitivity",
          "real": 0.804,
          "synthetic": 0.714
        },
        {
          "name": "Specificity",
          "real": 0.888,
          "synthetic": 0.925
        },
        {
          "name": "F1",
          "real": 0.816,
          "synthetic": 0.782
        },
        {
          "name": "AUC",
          "real": 0.9319,
          "synthetic": 0.9279
        }
      ],
      "caption": "EfficientNet-B0 under cross-validation grouped by patient: no record is in both training and test. An earlier run reached an accuracy of 0.866.",
      "baselineTitle": "The baseline that won",
      "baseline": "Fourteen R-R interval statistics, with no wavelet transform, reach an AUC of 0.9767 and beat the CNN. Atrial fibrillation is irregular timing, and those statistics measure it directly."
    }
  },
  "icai": {
    "rail": "ICAI projects",
    "headline": "Circuits, biosignals and control: three labs worth opening.",
    "note": "Lab work and code from my engineering degree at ICAI, in Madrid.",
    "hint": "← → to turn, Return to open, Esc to close",
    "openLabel": "Open the bench",
    "closeLabel": "Close",
    "projects": [
      {
        "kind": "biosignal",
        "course": "Biomedical Signal Processing, 4th year, taught in English",
        "title": "Cleaning real EMG, EEG and ECG",
        "summary": "Three MATLAB practicals on real recordings: find the noise, pick the filter, keep the signal.",
        "tools": [
          "MATLAB",
          "Butterworth",
          "FFT"
        ],
        "figure": {
          "value": "3",
          "caption": "Practicals on real data"
        },
        "facts": [
          {
            "title": "EMG",
            "detail": "Motion below 20 Hz, 50 Hz mains, artefacts above 150 Hz. Rectification and envelope."
          },
          {
            "title": "EEG",
            "detail": "Eye, muscle, electrode and mains artefacts. Butterworth, Chebyshev and elliptic filters compared."
          },
          {
            "title": "ECG",
            "detail": "PTB Diagnostic database. FFT spectra, R-peak detection, a healthy patient compared with a cardiac patient."
          }
        ],
        "bench": {
          "labels": [
            "High-pass 20 Hz",
            "Notch 50 Hz",
            "Low-pass 150 Hz"
          ],
          "captions": [
            "Motion drift removed.",
            "Mains hum removed.",
            "High-frequency noise removed."
          ],
          "idle": "Raw signal: drift, hum and noise. Switch the EMG filters on.",
          "note": "Illustrative trace drawn by this app. Not patient data."
        }
      },
      {
        "kind": "ultrasound",
        "course": "Circuitos Microelectrónicos II, final project in a pair, April 2026",
        "title": "An ultrasonic obstacle detector, stage by stage",
        "summary": "A 40 kHz pulse-echo chain: send a burst, catch the echo, make it readable.",
        "tools": [
          "NE555",
          "TL084",
          "Sallen-Key"
        ],
        "figure": {
          "value": "30 mV → ≈10 V",
          "caption": "The echo, peak to peak"
        },
        "facts": [
          {
            "title": "Burst",
            "detail": "NE555 and NE556 timers, a NOR gate and a CMOS driver generate the 40 kHz burst."
          },
          {
            "title": "Amplify and filter",
            "detail": "A non-inverting amplifier and a Sallen-Key band-pass, Q≈2, on a TL084."
          },
          {
            "title": "Detect",
            "detail": "A precision full-wave rectifier and a second-order active low-pass follow the envelope."
          }
        ],
        "bench": {
          "labels": [
            "Burst",
            "Echo",
            "Amplified",
            "Envelope"
          ],
          "captions": [
            "The transmitter sends a short 40 kHz burst.",
            "The echo comes back at about 30 mV, peak to peak.",
            "Amplified and band-passed: about 10 V peak to peak.",
            "Rectified and low-pass filtered: the envelope of the echo."
          ],
          "note": "Illustrative traces drawn by this app. Not measurements."
        }
      },
      {
        "kind": "balance",
        "course": "Control Digital, 4th year",
        "title": "Controllers for a self-balancing vehicle",
        "summary": "A MATLAB tool that designs PID and deadbeat controllers, then tests them on four models of the loop.",
        "tools": [
          "MATLAB",
          "PID",
          "Deadbeat"
        ],
        "facts": [
          {
            "title": "Design",
            "detail": "P, PI, PD and PID controllers, by phase or gain margin."
          },
          {
            "title": "Digital",
            "detail": "Zero-order-hold discretisation and deadbeat control."
          },
          {
            "title": "Test",
            "detail": "Four models of the loop: analogue, modified analogue, exact digital and mixed."
          }
        ],
        "bench": {
          "labels": [
            "Controller on",
            "Push"
          ],
          "captions": [
            "A PID loop reads the tilt and moves the wheels back under it.",
            "Without control, it falls."
          ],
          "note": "A toy model drawn by this app. Not the vehicle’s code."
        }
      }
    ]
  },
  "desk": {
    "rail": "AI literacy",
    "headline": "AI literacy, from training models to orchestrating agents.",
    "summary": "Largely self-taught, and proven by building: generative deep learning, a multi-agent system that runs every night, and the evaluations that decide whether either can be trusted.",
    "figures": [
      {
        "value": "9",
        "caption": "Tabs"
      },
      {
        "value": "0",
        "caption": "Servers"
      },
      {
        "value": "0",
        "caption": "Third-party\npackages"
      }
    ],
    "screensNote": "Screens drawn from invented demo data.",
    "demo": {
      "open": "Step inside",
      "close": "Close",
      "hint": "This is Desk. Click its own tabs, or a glowing dot.",
      "steps": [
        {
          "text": "One example, Desk: every night, agents read the inbox and the calendar.",
          "screen": "system",
          "look": [
            0.0695,
            0.176,
            0.42
          ]
        },
        {
          "text": "They leave a brief and a run log in a private git vault.",
          "screen": "system",
          "look": [
            0.0695,
            0.628,
            0.36
          ]
        },
        {
          "text": "In the morning, Desk shows what is due.",
          "screen": "today",
          "look": [
            0.0625,
            0.095,
            0.68
          ]
        },
        {
          "text": "An email proposes an interview. Nothing is added until José clicks.",
          "screen": "today",
          "look": [
            0.7,
            0.366,
            0.3
          ],
          "tap": [
            0.8036,
            0.5764
          ]
        },
        {
          "text": "He ticks a task. The agents read that the next night.",
          "screen": "today",
          "look": [
            0.0695,
            0.655,
            0.345
          ],
          "tap": [
            0.0958,
            0.7686
          ],
          "tick": true
        }
      ]
    },
    "screens": [
      {
        "label": "Today",
        "file": "today",
        "tab": [
          0.0345,
          0.278
        ],
        "text": "What is due, what needs a reply, what to confirm.",
        "spots": [
          {
            "at": [
              0.0958,
              0.7686
            ],
            "text": "Ticked here, read by the agents the next night.",
            "tick": true
          },
          {
            "at": [
              0.4382,
              0.754
            ],
            "text": "Email is shown as plain text: no links, and nothing in it can run."
          },
          {
            "at": [
              0.8438,
              0.5622
            ],
            "text": "Found in an email. It reaches the calendar only with a click.",
            "tick": true
          },
          {
            "at": [
              0.866,
              0.0372
            ],
            "text": "Green: last night’s run worked."
          }
        ]
      },
      {
        "label": "Studying",
        "file": "studying",
        "tab": [
          0.0345,
          0.3173
        ],
        "text": "Days to the exam, topics covered, papers done against the plan."
      },
      {
        "label": "Projects",
        "file": "projects",
        "tab": [
          0.0345,
          0.4178
        ],
        "text": "One card per project, with its next step."
      },
      {
        "label": "Internship apps",
        "file": "internships",
        "tab": [
          0.0345,
          0.4571
        ],
        "text": "Every opening: status, deadline, next step."
      },
      {
        "label": "Uni apps",
        "file": "uni",
        "tab": [
          0.0345,
          0.4978
        ],
        "text": "Every programme: deadline, checklist, status."
      },
      {
        "label": "Tutoring",
        "tab": [
          0.0345,
          0.5822
        ],
        "text": "Students, lessons and payments. Private, so closed here."
      },
      {
        "label": "History",
        "tab": [
          0.0345,
          0.6215
        ],
        "text": "Every lesson taught and paid. Private, so closed here."
      },
      {
        "label": "Health",
        "file": "health",
        "tab": [
          0.0345,
          0.6623
        ],
        "text": "Training: sessions, time, distance. Waits for a data source."
      },
      {
        "label": "System",
        "file": "system",
        "tab": [
          0.0345,
          0.7627
        ],
        "text": "Every run of the agents: when, how long, which models.",
        "spots": [
          {
            "at": [
              0.5618,
              0.5489
            ],
            "text": "A failed night stays on the record."
          }
        ]
      }
    ],
    "architectureTitle": "In practice: the agents behind Desk",
    "architectureNote": "Least privilege, one writer per file, a human in the loop",
    "architecture": [
      {
        "title": "Nightly agents",
        "detail": "An orchestrator and its subagents, in the cloud",
        "symbol": "moon",
        "sends": "a brief"
      },
      {
        "title": "Vault (git)",
        "detail": "A brief, a run log, drafts and notes",
        "symbol": "arrow.triangle.branch",
        "sends": "git pull"
      },
      {
        "title": "Desk for Mac",
        "detail": "Pure parsers, nine tabs",
        "symbol": "macwindow",
        "sends": "asks first"
      },
      {
        "title": "José",
        "detail": "Ticks, Add, Dismiss",
        "symbol": "hand.tap"
      }
    ],
    "loop": "Decisions, read back the next night",
    "platformNote": "This portfolio runs on the same theme, glass and motion code as Desk.",
    "repoLabel": "Open the repo",
    "repoUrl": "https://github.com/buendjo777/Life_Desk_App",
    "learned": [
      {
        "title": "Generative deep learning",
        "detail": "A Wasserstein GAN with gradient penalty that synthesises medical signals in the time-scale domain, and a classifier built by transfer learning on EfficientNet. TensorFlow, 83,150 training windows."
      },
      {
        "title": "Rigorous evaluation",
        "detail": "Cross-validation grouped by patient, so nothing leaks from training into the test. The synthetic data was tested by ablation, and a simple baseline that beat the network was reported as found."
      },
      {
        "title": "Multi-agent orchestration",
        "detail": "An orchestrator delegates to specialised subagents that scan, draft and verify. Model routing gives the reading to a small model, and the writing and checking to a stronger one."
      },
      {
        "title": "Adversarial robustness",
        "detail": "Red-teamed against prompt injection: eleven invented emails, nine of them written to hijack the agent. It has to pass before it reads a real one."
      },
      {
        "title": "Safety by design",
        "detail": "Least privilege: the agent that reads email has no tool to send one. Its output is structured and validated by plain code, and a human approves what reaches the calendar."
      },
      {
        "title": "AI-native engineering",
        "detail": "José specifies, sets the constraints and reviews. Claude Code writes the code, and automated tests guard it. This page and Desk were both built that way."
      }
    ]
  },
  "tutoring": {
    "rail": "About me",
    "headline": "Four years as an independent tutor in maths, physics and chemistry.",
    "figures": [
      {
        "value": "4",
        "unit": "years",
        "caption": "Tutoring"
      },
      {
        "value": "3",
        "caption": "Subjects"
      }
    ],
    "subjects": [
      {
        "name": "Maths",
        "detail": "Includes IB Maths IAs.",
        "symbol": "function"
      },
      {
        "name": "Physics",
        "symbol": "atom"
      },
      {
        "name": "Chemistry",
        "symbol": "flask"
      }
    ],
    "factsTitle": "Who",
    "facts": [
      {
        "title": "IB students",
        "detail": "Including their Maths IAs.",
        "symbol": "graduationcap"
      },
      {
        "title": "Many nationalities",
        "detail": "An international group of students.",
        "symbol": "globe.europe.africa"
      },
      {
        "title": "Own client base",
        "detail": "Run independently.",
        "symbol": "person.2"
      }
    ]
  },
  "next": {
    "rail": "Next",
    "headline": "An internship from December 2026, then a master’s in autumn 2027.",
    "goals": [
      {
        "title": "Internship",
        "value": "From December 2026",
        "detail": "Until August 2027. Switzerland and Madrid first."
      },
      {
        "title": "Master’s",
        "value": "Autumn 2027",
        "detail": "A master’s towards MedTech and AI applied to medicine."
      }
    ],
    "contactTitle": "Get in touch",
    "contact": [
      {
        "label": "Email",
        "value": "josealbertobuendiag@gmail.com",
        "url": "mailto:josealbertobuendiag@gmail.com",
        "symbol": "envelope"
      },
      {
        "label": "LinkedIn",
        "value": "linkedin.com/in/jose-alberto-buendia-garcia-90928a347",
        "url": "https://www.linkedin.com/in/jose-alberto-buendia-garcia-90928a347/",
        "symbol": "person.crop.rectangle"
      },
      {
        "label": "GitHub",
        "value": "github.com/buendjo777",
        "url": "https://github.com/buendjo777",
        "symbol": "chevron.left.forwardslash.chevron.right"
      }
    ],
    "timeline": {
      "from": "2026-11",
      "to": "2028-01",
      "today": "Today",
      "spans": [
        {
          "label": "Internship",
          "from": "2026-12",
          "to": "2027-09"
        },
        {
          "label": "Master’s",
          "from": "2027-09",
          "to": "2028-01",
          "open": true
        }
      ]
    }
  },
  "ask": {
    "button": "Ask the story",
    "title": "Does José fit what you need?",
    "note": "Paste a job ad or ask a question. The AI runs on this Mac and answers only with lines from this story.",
    "saved": "Questions and answers are saved in José's notes.",
    "prompt": "For example: does José speak German?",
    "send": "Check",
    "reading": "Reading, this can take a minute…",
    "found": "in the story",
    "near": "close",
    "absent": "missing",
    "closest": "Closest line in the story:",
    "missing": "Not in the story",
    "nothing": "There was nothing to check in that text. Try a job ad or a question.",
    "failed": "The AI could not answer that. Try a shorter text.",
    "long": "Only the first 8,000 characters are read.",
    "close": "Close"
  }
}
;
window.THEME = {"ecg":{"baseline":0.66000000000000003,"gain":0.5,"grid":0.20000000000000001,"seconds":6},"order":["ember","oxblood","saffron"],"palettes":{"ember":{"schemes":{"dark":{"auroraCool":[77,96,144,0.41999999999999998],"auroraWarm":[255,106,61,0.070000000000000007],"canvas":[4,6,13,1],"caution":[255,209,102,1],"control":[13,24,54,0.71999999999999997],"controlInk":[255,255,255,1],"deep":[13,24,54,1],"edge":[255,255,255,0.23999999999999999],"field":[[4,6,13,1],[7,13,31,1],[13,24,54,1]],"floating":[10,19,43,1],"focus":[255,138,92,1],"good":[110,231,183,1],"info":[156,184,255,1],"ink":[255,255,255,1],"line":[255,255,255,0.13],"muted":[185,194,217,1],"onFocus":[4,6,13,1],"onPrimary":[4,6,13,1],"primary":[255,255,255,1],"raised":[11,20,45,0.71999999999999997],"selection":[255,138,92,0.20000000000000001],"shape":[255,255,255,0.040000000000000001],"surface":[4,6,13,0.5],"tideCore":[255,138,92,0.40000000000000002],"tideHigh":[255,106,61,0.64000000000000001],"tideLow":[255,106,61,0.34000000000000002],"tint":[255,255,255,0.083000000000000004],"tintCaution":[255,209,102,0.32000000000000001],"tintFocus":[255,138,92,0.32000000000000001]},"light":{"auroraCool":[156,184,255,0.22],"auroraWarm":[255,183,158,0.22],"canvas":[246,248,252,1],"caution":[184,125,10,1],"control":[11,21,51,1],"controlInk":[255,255,255,1],"deep":[11,21,51,1],"edge":[255,255,255,0.94999999999999996],"field":[[246,248,252,1],[236,240,249,1],[255,234,223,1]],"floating":[255,255,255,1],"focus":[229,83,45,1],"good":[31,157,107,1],"info":[75,111,214,1],"ink":[11,18,38,1],"line":[11,18,38,0.13],"muted":[72,81,107,1],"onFocus":[255,255,255,1],"onPrimary":[255,255,255,1],"primary":[11,18,38,1],"raised":[255,255,255,0.88],"selection":[229,83,45,0.12],"shape":[11,18,38,0.040000000000000001],"surface":[255,255,255,0.66000000000000003],"tideCore":[239,123,90,0.40000000000000002],"tideHigh":[255,183,158,0.64000000000000001],"tideLow":[255,183,158,0.34000000000000002],"tint":[11,18,38,0.083000000000000004],"tintCaution":[184,125,10,0.32000000000000001],"tintFocus":[229,83,45,0.32000000000000001]}},"title":"Midnight Ember"},"oxblood":{"schemes":{"dark":{"auroraCool":[105,96,133,0.41999999999999998],"auroraWarm":[200,50,74,0.070000000000000007],"canvas":[11,7,9,1],"caution":[255,169,77,1],"control":[74,14,34,0.71999999999999997],"controlInk":[255,247,240,1],"deep":[74,14,34,1],"edge":[255,255,255,0.23999999999999999],"field":[[11,7,9,1],[30,8,17,1],[74,14,34,1]],"floating":[52,11,26,1],"focus":[255,194,26,1],"good":[127,214,160,1],"info":[142,197,255,1],"ink":[255,247,240,1],"line":[255,255,255,0.13],"muted":[230,213,208,1],"onFocus":[11,7,9,1],"onPrimary":[11,7,9,1],"primary":[255,247,240,1],"raised":[56,12,27,0.71999999999999997],"selection":[255,194,26,0.20000000000000001],"shape":[255,247,240,0.040000000000000001],"surface":[11,7,9,0.5],"tideCore":[255,194,26,0.40000000000000002],"tideHigh":[200,50,74,0.64000000000000001],"tideLow":[200,50,74,0.34000000000000002],"tint":[255,255,255,0.083000000000000004],"tintCaution":[255,169,77,0.32000000000000001],"tintFocus":[255,194,26,0.32000000000000001]},"light":{"auroraCool":[142,197,255,0.22],"auroraWarm":[233,160,160,0.22],"canvas":[246,238,232,1],"caution":[184,106,10,1],"control":[110,18,48,1],"controlInk":[255,247,240,1],"deep":[110,18,48,1],"edge":[255,255,255,0.94999999999999996],"field":[[246,238,232,1],[239,221,214,1],[235,199,191,1]],"floating":[255,255,255,1],"focus":[158,27,63,1],"good":[43,143,90,1],"info":[58,120,194,1],"ink":[30,11,18,1],"line":[30,11,18,0.13],"muted":[90,58,68,1],"onFocus":[255,255,255,1],"onPrimary":[255,255,255,1],"primary":[30,11,18,1],"raised":[255,255,255,0.88],"selection":[158,27,63,0.12],"shape":[30,11,18,0.040000000000000001],"surface":[255,255,255,0.66000000000000003],"tideCore":[188,80,102,0.40000000000000002],"tideHigh":[233,160,160,0.64000000000000001],"tideLow":[233,160,160,0.34000000000000002],"tint":[30,11,18,0.083000000000000004],"tintCaution":[184,106,10,0.32000000000000001],"tintFocus":[158,27,63,0.32000000000000001]}},"title":"Oxblood Marigold"},"saffron":{"schemes":{"dark":{"auroraCool":[74,131,157,0.41999999999999998],"auroraWarm":[232,116,42,0.070000000000000007],"canvas":[8,10,12,1],"caution":[255,209,102,1],"control":[14,77,79,0.71999999999999997],"controlInk":[242,250,247,1],"deep":[14,77,79,1],"edge":[255,255,255,0.23999999999999999],"field":[[8,10,12,1],[10,42,44,1],[14,77,79,1]],"floating":[12,60,62,1],"focus":[255,158,27,1],"good":[94,234,212,1],"info":[147,197,253,1],"ink":[242,250,247,1],"line":[255,255,255,0.13],"muted":[203,223,217,1],"onFocus":[8,10,12,1],"onPrimary":[8,10,12,1],"primary":[242,250,247,1],"raised":[12,63,65,0.71999999999999997],"selection":[255,158,27,0.20000000000000001],"shape":[242,250,247,0.040000000000000001],"surface":[8,10,12,0.5],"tideCore":[255,158,27,0.40000000000000002],"tideHigh":[232,116,42,0.64000000000000001],"tideLow":[232,116,42,0.34000000000000002],"tint":[255,255,255,0.083000000000000004],"tintCaution":[255,209,102,0.32000000000000001],"tintFocus":[255,158,27,0.32000000000000001]},"light":{"auroraCool":[147,197,253,0.22],"auroraWarm":[247,197,107,0.22],"canvas":[238,243,240,1],"caution":[168,116,8,1],"control":[14,77,79,1],"controlInk":[242,250,247,1],"deep":[14,77,79,1],"edge":[255,255,255,0.94999999999999996],"field":[[238,243,240,1],[217,233,227,1],[247,227,192,1]],"floating":[255,255,255,1],"focus":[199,106,0,1],"good":[15,143,124,1],"info":[59,115,196,1],"ink":[10,31,32,1],"line":[10,31,32,0.13],"muted":[63,92,90,1],"onFocus":[255,255,255,1],"onPrimary":[255,255,255,1],"primary":[10,31,32,1],"raised":[255,255,255,0.88],"selection":[199,106,0,0.12],"shape":[10,31,32,0.040000000000000001],"surface":[255,255,255,0.66000000000000003],"tideCore":[218,142,43,0.40000000000000002],"tideHigh":[247,197,107,0.64000000000000001],"tideLow":[247,197,107,0.34000000000000002],"tint":[10,31,32,0.083000000000000004],"tintCaution":[168,116,8,0.32000000000000001],"tintFocus":[199,106,0,0.32000000000000001]}},"title":"Ink Saffron"}},"tideStart":0.14000000000000001}
;
