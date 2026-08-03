# OurSky — Reddit launch posts

Three posts for three different subreddits. They are not interchangeable. The LDR crowd wants
the story, the dev crowd wants the build, the Apple crowd wants the features. Posting the same
text to all three is the fastest way to get flagged as a spammer.

**Fill in every `{brace}` with something true.** Reddit is unusually good at smelling a
fabricated origin story, and if it gets caught the app is dead in that community permanently.
If the LDR story isn't yours, skip post 1 entirely and lead with post 2, which works fine as
"I built this for someone else."

---

## Post 1 — r/LongDistance (primary target)

**Read the sidebar rules before posting.** Most LDR subs restrict or ban self-promotion, and
some require mod approval even for free apps. Message the mods first, tell them it's free and
you built it, and ask if you can post. A "yes" from a mod also means the post won't get pulled
four hours in when it's finally getting traction. If they say no, don't post anyway with a
throwaway. It never works and it's not worth the community.

**Title:**
> I got tired of doing timezone math at 6am so I built a weather app that shows both cities at once

**Body:**

```
not sure if this kind of thing is allowed here, mods feel free to nuke it.

{my girlfriend is in Paris, I'm in San Francisco. 9 hours, 8954 km, going on two years.}

the thing that finally got to me wasn't the big stuff. it was that I had two weather
apps on my phone and still couldn't ever remember if she was awake. I've sent "good
morning" at 3am her time more times than I want to admit.

so I built the thing I actually wanted. it's one screen with both cities on it. my
temp, her temp, the distance sitting in between.

the part I didn't expect to care about is the sun arcs. it shows where each of us is
in our day and writes a line under it. stuff like "your stars, her sunshine" or "both
under the stars tonight". when our sunsets land within about 15 minutes of each other
it says "watching the same sunset". I know that's a small thing. it gets me anyway.

there's a moon arc too, because the phase is genuinely the same for both of us. it's
the only part of this that isn't a metaphor.

other stuff that ended up in it:

if it's storming where she is, a button shows up that texts her "stay safe in the
storm". snow gets "stay warm". I use it way more than I expected, mostly because I'm
not checking her weather at 2pm on a tuesday, but the app is.

one notification in the morning with both forecasts. you pick the hour. some people
set it to their partner's morning instead of their own, which I thought was a bug
report at first.

a lock screen live activity with both temps and the distance, so I don't have to open
anything.

an apple watch complication called both skies. this is the one I use every single day.

and when you're finally in the same city it notices, and the whole screen collapses
into one card that says "under the same sky". I built that screen first and then spent
{four months} on everything else so I'd get to use it.

it's free. weather comes from apple's weatherkit and open-meteo, no account, no signup.
there's a paid tier for a few extras but everything in the screenshots is the free
version.

{LINK}

happy to answer anything. and if you've got a better line than "your stars, her
sunshine" I will genuinely put it in the app.
```

Attach 3 to 5 images, not 8. Use `01_two_skies.png`, `08_golden_hour.png`, `03_same_moon.png`,
`07_same_sky.png`. Reddit's gallery viewer loses people after about five.

---

## Post 2 — r/SideProject, r/iOSProgramming, r/indiehackers

Dev audience. They want the messy parts, and they're allergic to polish.

**Title:**
> Spent {4 months} building a two-city weather app for long distance couples. Shipped it. Here's what went wrong.

**Body:**

```
{Long distance, 9 timezones.} Built a weather app that shows my city and hers on one
screen instead of me swiping between two apps like an idiot.

Stack is SwiftUI, WeatherKit + Open-Meteo, CloudKit, WidgetKit, ActivityKit, watchOS.
Solo, nights and weekends.

Things that went badly:

I started on OpenWeather's OneCall API and it kept throwing float parse errors on ARM.
I wrote a regex JSON sanitiser to strip the offending fields before decoding, which
worked, and which I am not proud of. Last week I finally ripped OpenWeather out
entirely. The only thing it was still giving me was moon phase and moonrise/moonset, so
I wrote that myself. 93 lines of astronomy. Deleted about 150 lines of workaround to
add it. Net win and the app got faster.

The live activity kept going stale overnight and showing yesterday's sunset. I was
computing the refresh window off the wrong timezone offset, which is the single most
predictable bug you can have in an app whose entire premise is two timezones.

My main view file is {12,000} lines. I know. I know. It started as a prototype and then
the prototype shipped, as they do.

Hardest non-obvious problem: "what time is it for them" is easy, but "are we in the
same part of our day" is not. Ended up computing both sunrise/sunset pairs against
local hour and generating a line from the delta. If our sunsets are within 15 min it
says "watching the same sunset". That one line took longer than the entire five-day
forecast view.

Best decision: building the reunion screen first. When both cities match, the dashboard
becomes one card that says "under the same sky". Having the emotional payoff already
built is what got me through {four months} of AQI charts.

It's free, paid tier for a couple of extras. Not expecting to make money on this one,
{I built it for one specific person and everyone else is a bonus.}

{LINK}

Roast the app or the code, I'll take either.
```

---

## Post 3 — r/apple, r/iosapps, r/AppleWatch

Feature-forward, short, no feelings. This crowd downvotes sentiment and upvotes a good
complication.

**Title:**
> Made a weather app that shows two cities side by side, with a watch complication for both

**Body:**

```
Built this because I needed one screen showing my weather and my partner's, {9 timezones
apart}, instead of two apps.

- Both cities on one card, hourly and 5 day for each, side by side
- Sun and moon arcs for both locations, with sunrise/sunset delta
- Lock screen live activity with both temps and the distance
- Widgets in all three sizes
- Watch complication showing both temps at once
- WeatherKit or Open-Meteo (HRRR + GFS), your pick, per city
- AQI, dew point, pressure, UV, gusts, rain probability, all doubled up

Free, no account. Paid tier exists for radar and a couple of extras.

{LINK}
```

---

## How to not get this removed

- **Read the sidebar. Every time.** Rules differ wildly between these subs.
- **Post to one subreddit per day, maximum.** Same-day crossposting is the strongest spam
  signal Reddit has.
- **Your account needs history.** A one-week-old account with zero comments posting an app
  link gets auto-filtered before a human ever sees it. If your account is new, spend two weeks
  just commenting normally in these subs first. This step is boring and it's the one that
  actually determines whether the post lands.
- **Put the link at the bottom**, once, in plain text. No UTM tags, no link shorteners, no
  "check it out 👉".
- **Best times:** Tuesday to Thursday, 8 to 10am ET. Avoid Friday and weekends.
- **Answer every comment for the first 6 hours.** Reply speed drives the ranking more than
  upvotes early on. Answer the critical ones first and publicly, especially anything about
  privacy or pricing.
- **When someone asks "why not just use X"**, don't get defensive. "Honestly you probably
  can, this just saves me the swiping" outperforms any feature argument.

---

## Verify before you post

Two claims in these drafts need you to confirm them against the app as shipped:

1. **"everything in the screenshots is the free version."** Storm Radar and AI Vibe Check are
   premium. Check that none of the images you attach shows either one, or cut the sentence.
2. **Privacy.** I deliberately wrote "no account, no signup" and nothing stronger. Don't add
   "I don't collect anything" — AI Vibe Check POSTs city names, partner names, and conditions
   to your Cloudflare worker. It's premium-only and probably fine, but say it accurately if
   anyone asks, because on Reddit someone will.

---

## Keeping it human when you edit

The drafts are written to sound like a person. These are the things that give AI text away, so
don't reintroduce them:

- **Em dashes.** There isn't one in any of the three posts. Keep it that way.
- **Rule of three.** "It's fast, simple, and beautiful." Nobody writes like this unprompted.
- **Bolded feature headers** in a personal story post.
- **"Excited to announce", "game-changer", "seamlessly", "delve", "elevate", "in today's
  world".**
- **Perfect capitalization** in the LDR post. It's currently all lowercase on purpose. If you
  normally capitalize, capitalize it, but be consistent with how you actually type.
- **Every paragraph being the same length.** Real writing has one-line paragraphs next to
  six-line ones.

Things that make it read as real, which are already in there: admitting the 12,000 line file,
the 3am text, "I know. I know.", asking for better copy in the comments, and offering to be
roasted. Keep at least two of those in whatever you post.
