# FadeSignal

**Customers rarely say they are leaving. They just order a little less each week.** FadeSignal spots the change early and tells the seller who to call and why.

A working prototype on Salesforce and Agentforce by Yuki Sheikh, built with AI-assisted development.

> Harborline Supply is a fictional company and all data is made up. This is a portfolio prototype, not a product in use by customers.

**[Live demo](https://orgfarm-aefc107314-dev-ed.develop.my.site.com/fadesignal/)** (no sign-in). Use the seller's app: see who to call, find out why, and mark what you did. Your clicks stay in your browser.

![The FadeSignal public demo: scorecard, accounts to call and one account in detail](docs/hero.jpg)

## The problem

A wholesale distributor notices when a customer cancels. It does not notice one who slowly orders less, because no single week looks alarming.

## Who the customers are: B2B accounts

Harborline sells to other businesses, such as hotels, restaurants and builders. Winning the first deal is the start. The value comes from the orders that follow, year after year.

| Stage | In Salesforce | Team that usually leads | What they need to know |
|---|---|---|---|
| 1. A business shows interest | Lead | Marketing and sales development | Is this a good fit? |
| 2. The lead qualifies | Lead converts to an Account, a Contact and an Opportunity | Sales | What do they need, and what is it worth? |
| 3. The deal is won | Opportunity is Closed Won | Sales, then a handoff to the account owner | What did we agree to? |
| **4. The customer keeps ordering** | **Account, for as long as they stay a customer** | **Account owner, with service and operations** | **Are they still ordering as they normally do?** |

**FadeSignal works at stage 4.** An account can look healthy because the deal was won, while its orders slowly drop. New deals with the same customer are new Opportunities on the same Account, and the assistant includes the open ones when it explains a drop.

Stages 1 to 3 are the business context. This prototype does not include lead or deal management.

## Product decisions

| Decision | Why |
|---|---|
| Compare each customer with itself | A small account that halves its orders matters. One company-wide threshold would miss it. |
| Simple rules before machine learning | A seller can check the reason in seconds. Trust comes first. |
| Put it where sellers already work | The signal is a task and a card on the account page, not another dashboard. |
| AI drafts, people send | The assistant explains and drafts. It has no action that contacts a customer. |

**Left out of the first version:** a churn prediction model, automatic messages to customers, and competitor pricing data.

## The rule

An account is flagged when its weekly orders stay **20% or more below its own 13-week normal for 3 or more weeks in a row**.

- **Normal** is the average of the 13 weeks before the latest 3.
- **Decline %** is `(1 − latest 3-week average ÷ normal) × 100`.
- **Revenue at risk** is `(normal weekly revenue − latest 3-week average) × 52`.
- Accounts with under 16 weeks of history are skipped.
- An open signal is updated, never duplicated.

![Alder Creek Builders after a visitor marks it contacted](docs/demo.jpg)

## How it is built

| Step | Piece | What it does |
|---|---|---|
| Detect | `FadeDetector` (Apex batch, schedulable) | Checks each account against its normal level and creates a `Fade_Signal__c` |
| Assign | `Fade_Signal_Create_Seller_Task` (Flow) | Gives the account owner a high-priority task, due in 3 days |
| Show | `fadeSignalList`, `fadeSignalCard`, `fadeScorecard` (LWC) | Ranked list, account page card, live scorecard |
| Explain | `FadeSignal_Assistant` (Agentforce, Agent Script) | Lists accounts to call, explains a drop, drafts outreach |
| Ask | `fadeAssistant`, `fadePanel` (LWC) | A chat on the home and account pages, and the Agentforce panel set to this agent |
| Share | `fadeShowcase`, `fadeReadme` (LWC) on an Experience Cloud site | A hands-on version of the seller's app for visitors |

## The assistant inside the app

Sellers can ask the assistant from the home page or from an account page. On an account page it already knows which account is on screen, so "why is this one dropping?" works.

Salesforce's own Agentforce panel starts on the first agent in the org. A small component in the app's bottom bar switches it to the FadeSignal Assistant when the app loads.

The chat is for signed-in sellers only. The public demo shows recorded answers instead.

## Security

- Accounts, cases and opportunities are private. FadeSignal has its own record types, and a sharing rule opens its accounts to the FadeSignal seller role only. Tests check that a seller never gets another app's accounts.
- The seller permission set opens the FadeSignal app and its assistant, and no other app or agent.
- Seller-facing Apex runs `with sharing` and in user mode, so sellers and the assistant only see records they can already access.
- Public visitors get access to one Apex class and no objects or fields. That class takes no input, reads only accounts marked as sample data, returns no record IDs and never writes.
- `FadeSignalShowcaseTests` checks that other accounts never appear.

## What testing the assistant caught

Before publishing, a review of three drafts found two problems. Two of the three greeted the customer by the seller's name, and none of them ended with the "Draft only" reminder. The drafting rules only applied in one part of the assistant, so follow-up requests could skip them.

The rules now apply to every reply, and the account facts say clearly who the seller is. In 8 test conversations after the fix, two per flagged account, all 8 drafts followed the rules.

## How the public demo works

- **Live from Salesforce:** accounts, order history, flags, tasks and the starting scorecard.
- **Only in the visitor's browser:** marking an account contacted, stabilized or dismissed. `scorecard.js` replays those clicks using the same rules as the Apex scorecard.
- **Recorded:** the assistant's answers, shown word for word. A public chat would store visitors' messages.

## Known limits

- I have not chatted with the assistant while signed in as a seller. Sellers may need an Agentforce license that this free org has only one of.
- The Agentforce panel opens and closes by itself in the first seconds after the app loads, while it switches agents.

## How I would launch it

1. Test the rule against past lost customers: would it have caught them in time?
2. Pilot with a small group of sellers and a comparison group.
3. Tune the threshold if too many signals are false alarms.
4. Expand only if flagged accounts recover more often than the comparison group.

## Run it yourself

You need the Salesforce CLI and an org with Agentforce and Digital Experiences turned on.

```bash
sf org login web --alias fadesignal
sf project deploy start --source-dir force-app/main/default/objects --source-dir force-app/main/default/classes --source-dir force-app/main/default/roles --target-org fadesignal
sf agent publish authoring-bundle --api-name FadeSignal_Assistant --target-org fadesignal
sf agent activate --api-name FadeSignal_Assistant --version 1 --target-org fadesignal
sf project deploy start --source-dir force-app/main/default/lwc --source-dir force-app/main/default/tabs --source-dir force-app/main/default/flexipages --source-dir force-app/main/default/flows --source-dir force-app/main/default/applications --source-dir force-app/main/default/permissionsets --target-org fadesignal
sf org assign permset --name FadeSignal_User --target-org fadesignal
sf apex run --file scripts/seed-demo-data.apex --target-org fadesignal
sf apex run test --test-level RunLocalTests --wait 10 --target-org fadesignal
```

Then open **App Launcher → FadeSignal**.

To limit sellers to FadeSignal records, set Account, Case and Opportunity to **Private** in Setup > Sharing Settings, then deploy the sharing rule and give your sellers the `FadeSignal Seller` role:

```bash
sf project deploy start --source-dir force-app/main/default/sharingRules --target-org fadesignal
```

I have not tested a full install in a new org.

The public page is in `digitalExperiences/site/FadeSignal1`. To use it, first create a site named `FadeSignal` from the Build Your Own (LWR) template, deploy that folder, and assign `FadeSignal_Public_Visitor` to the site's guest user.
