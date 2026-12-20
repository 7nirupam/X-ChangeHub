# Career studio · Build 7
19 December 2026

## What a learner does

A learner sets a target role, current experience, weekly time and preferred learning formats in Learn. The existing four-week roadmap gives a starting schedule. Career studio adds five milestones, each with a lesson, a knowledge check and an assignment. Milestones advance on evidence, independently of calendar weeks.

| Milestone | Example for a junior DevOps learner | Evidence to submit |
|---|---|---|
| Find your gaps | Compare two target job descriptions with current skills | One missing skill and an example of a skill already demonstrated |
| Guided practice | Follow a reproducible build and deployment exercise | Steps, expected outcome and how a failure was diagnosed |
| Portfolio project | Ship a small app with automated deployment | A short project explanation, decisions and a measured result |
| Mock interview | Explain an incident and how service was restored | A specific answer showing individual contribution and reflection |
| Job applications | Tailor an application to a real vacancy the learner selected | A requirement-to-evidence match, an application plan and follow-up date |

These are examples. The model generates the actual lesson material and exercises after consent. The application accepts text evidence, without independently verifying repositories, certifications or job offers. Completing the course indicates practice progress. It does not certify employability or guarantee a job.

## Team responsibilities

1. Publish reviewed resources and workshops in Content. Keep sensitive details out of public session descriptions.
2. Offer mentor sessions for difficult topics, portfolio critique and interview rehearsal. The learner books a session and chooses what to share. The model does not automatically forward personal work to mentors.
3. Use Support for questions and disputes about AI feedback. Review output quality and adjust the learning materials.
4. For a managed placement service, establish employer relationships, validate vacancies, collect consent before sharing resumes, and track referrals, interviews and offers. Those workflows are outside this build. Do not advertise guaranteed placements.

## AI activation and limits

Set GEMINI_API_KEY in Supabase Edge Function secrets. GEMINI_MODEL is optional and defaults to gemini-3.5-flash-lite. Keep provider credentials off the device. A Premium member with a saved roadmap opens Learn → Career studio and selects Use Gemini for this session. The admin role alone does not unlock Premium. The Razorpay test preview is separate.

The current lesson, goal, preferences, recent evidence and recent mentor messages inform the next step. The server keeps the last eight exchanges and twelve assignment reviews for the active goal. Changing goals resets active progress. The provider does not receive account email, call audio, private peer chats or device notes through the coach integration. A member can decline AI and follow the practice guide. Generated lessons require three questions and four choices each. Two correct answers unlock the assignment. A passing review advances the learner. Failed reviews can be revised. There is a 15-request daily model budget per Premium account. Provider errors can consume a request. Grading the quiz does not call the model.

## Daily learning points

Visits earn 1, correct daily quizzes 5, peer connections 15 and a passed mentor assignment 10. These four awards are capped once per India calendar day. A first win on each published challenge earns 25. The visit counts when the authenticated learning account loads. A peer connection requires matching session presence and does not prove a completed lesson. Points are separate from Firestore profile XP. The shared daily quiz rotates through ten curated questions.

## Verification

Automated checks cover duplicate awards, streak gaps, membership isolation, model response validation, quizzes, advancement, stale submissions, usage limits and narrow phone layouts. The deployed backend returned a four-choice daily quiz, kept the visit award at one on refresh, and denied mentor access to a non-Premium account. Actual provider quality, costs and device usability need validation with a configured key and an enrolled learner.
