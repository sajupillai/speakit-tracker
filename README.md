# SpeakIt Tracker

Students update their SpeakIt practice every day (done / not done, minutes, level or score, note).
Mentors see their classes, HODs their department, principal / management / admin everything.

- Students: create an account with register number and class; 7 pm reminder on days not updated.
- Its own Firebase project (separate from CoordiNet). The first account becomes admin.
- Staff create an account and the admin gives them a role (Staff / Mentor, HOD, Principal, Admin).
- Not-updated list to share on WhatsApp; Excel report for any period (one column per day).
- Admin / HOD: classes and mentors; task of the day.

Install page: https://sajupillai.github.io/speakit-tracker/install/

## Firebase setup (once)
1. Create a Firebase project (e.g. speakit-tracker), turn on Authentication → Email/Password and Firestore (asia-south1).
2. Add an Android app with package name `edu.college.speakit.speakit_tracker`, download `google-services.json` and put it in this repository.
3. Paste `firestore.rules` into Firestore → Rules → Publish.
4. Authentication → Settings → Authorized domains: add `sajupillai.github.io` (for the web version).
