# QuestFit Companion Spec (from Chris, 2026-10-14)

I'm going to change the design some and use companions in place of the heros. The companions will cross paths with the heroes along the way, but the companions will be the heros. map stats to each companion like you did with the heroes. 

This is a stronger direction. Making the companions the main heroes gives QuestFit much more personality and makes progression feel emotional: the user isn't just leveling a character, they're growing alongside a companion.
I’d keep the same five core stats, but make each companion naturally favor a different combination:
- STR — Strength: resistance training, progressive overload, strength milestones
- VIT — Vitality: nutrition consistency, protein, hydration
- END — Endurance: cardio, steps, conditioning
- AGI — Agility: mobility, flexibility, movement variety
- REC — Recovery: sleep, rest, recovery habits
1. Ember — The Dragon
Build: Warrior
Role: Strength / Discipline / Growth
Stat	Rating
STR	★★★★★
VIT	★★★★☆
END	★★★☆☆
AGI	★★☆☆☆
REC	★★★☆☆

Primary progression: Strength workouts, protein consistency, progressive overload.
Backstory
Ember hatched from an ancient egg found deep inside the Ashen Peaks, where dragons once trained alongside legendary warriors. Unlike the enormous dragons of old, Ember began small, impatient, and determined to prove that greatness isn't something you're born with—it's something you build.
Every challenge makes his scales tougher and his flame brighter. Ember is convinced that the user may be exactly the training partner he has been waiting for.
Intro
Hey! I'm Ember.
I've spent my whole life hearing stories about legendary dragons and the heroes who fought beside them. I'm not a legend yet—but neither journey starts that way.
Every workout we finish, every goal we hit, and every day we show up makes us stronger.
I have a feeling you and I are going to do some in...You don’t have to do this everywhere, but selectively it makes the companion feel integrated into the product.
Motivation library
I would actually build a fairly large content pool.
Something like:
150 generic lines
plus
75 unique lines per companion
plus
dynamic templates
Examples:
“Only {steps_remaining} steps left.”

“You’ve hit your protein goal {days_this_week} times this week.”

“That’s workout #{workout_count}.”

“You’re {xp_remaining} XP from Level {next_level}.”

That gives you hundreds of combinations without writing thousands of hardcoded messages.
One mechanic I think could be excellent
Let the user ask:
“How am I doing?”
Companion responds.
Ember:
“You trained 3 times this week and hit protein 4 days. Strong week. Recovery is the only stat falling behind.”

Orbit:
“Weekly analysis: nutrition consistency +12%, workouts on target, sleep below baseline.”

Willow:
“You moved more than last week! Let’s get one more walk in.”

Same data.
Different personality.
That’s fantastic differentiation.
Daily companion check-in
You could also occasionally start the day with:
How are you feeling today?

😄 Great
🙂 Good
😐 Okay
😴 Tired
😣 Rough
Then slightly adjust goals and messaging.
If tired:
Boulder:
“Then today we recover.”

Orbit:
“Recovery mode recommended.”

Willow:
“Easy day. A short walk still counts.”

That makes QuestFit feel supportive rather than demanding.
The key UX rule
I’d aim for:
80% encouragement
15% coaching
5% humor
Never guilt.
Never shame.
Never:
“You let me down.”

“Your streak is ruined.”

“You ate too much.”

Instead:
“Next quest starts now.”

That should basically become part of the QuestFit brand philosophy.
I’d make the companion system one of the core pillars
Tracking tells users what happened.
Analytics tells users what it means.
The companion tells users what to do next.
That gives you a really strong product structure:
Track → Understand → Encourage → Act → Reward
And it makes the companion useful, not just decorative.
