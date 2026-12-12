# Plenact iOS Development

## Reliability follow-ups — December 12, 2026

Prioritize a focused reliability pass before adding more features

### 1 — Confirm the launch-stall cause

- Add privacy-preserving startup timings for restoration, preparation, checked saves, and reveal
- Capture durations and failure categories without recording personal answers, addresses, Card content, or photos
- Obtain Omolola’s results on the corrected TestFlight build, including build/iOS/device details and whether the icons keep moving during a stall
- Compare connected and offline launches without requiring a reinstall or deleting user data
- The recent launch changes mitigate risks; the cause of her reported stall remains unconfirmed
- Track remaining synchronous persistence and presentation risks in [RISKS.md](../Doc/RISKS.md)

### 2 — Simplify swipe cleanup and navigation

- Start with a read-only review of the recently committed swipe-action and navigation changes
- Identify opportunities to centralize cleanup and reduce repeated wiring across navigation entry points
- Avoid waiting before navigation when no swipe action is exposed
- Preserve the verified slide-back behavior, separation of swipes from taps, original Focus row styling, scroll positions, and checked delete/Undo behavior
- Present concrete cleanup recommendations before changing the implementation

### 3 — Measure large-workspace performance

- Revisit **PLENACT-WEEK-MIDPOINT-HITCH-002** alongside the earlier **PLENACT-WEEK-MIDPOINT-HITCH-001** observations
- Compare empty and populated Weeks with increasing Card counts on a physical device
- Investigate the reported increase in midpoint-hitch duration as Lists contain more Cards
- Measure calendar decoding, whole-workspace scans, checked storage operations, and deferred maintenance using realistic numbers of Weeks, Cards, and templates
- Establish measurements before choosing optimizations; preserve migrations, persistence ordering, and recovery safeguards

## Notes

Main view layout for screen and main layout

## Key Features

- Daily Scheduling
- Task Management
- Personal Project Organization
- Team Brainstorming Activities
- Daily Notetaking
- Calendar Synchronization
- Storing Ideas
- Connecting with People in Work & Task Activities

## Plenact Value Propositions

- Therapy Centers
- Recovery Centers
- Traumatic Brain Injury Patients

## Opens

- Export to JSON
- Load from JSON
- Hold different users (e.g. Jim vs. Bob, or Personal vs. Office)

- Parent View (Planner, Labels, Notes, Attachments, ……?)

- Get Into TestFlight
- Get Into DataBase
- Get Value Streamed to a Windows Desktop App
- Get Value Streamed to a Web Browser

- Project README.mds

- Store a demo video to demo\

### Drafting

- Notes
- Time Management
- Journaling

### Plenact

- Planning & Task Organization

### Components

- Notes
- Visibility & Collaboration
- Time Management 
- Journaling
- Notifications
- Wiki
- App Integration (Chatbot, Drive, Amazon)
- Workflow Automation

### ?

- Sizing for card banner?
- Hyperlinks show cleaner?


## Targets

All versions of iPhone, Tablet & Desktop support
	
## Revision	
	
0 - Direct import from Plenact Cards & Lists app

