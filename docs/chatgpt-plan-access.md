# Letting Mia use a ChatGPT plan

Mia signs in with ChatGPT and spends the limits of the ChatGPT plan, without an API key. When the account belongs to a Business workspace, this can be closed by an admin setting. It has to be allowed on two levels, and the organization's ban overrides the workspace's permission.

Checked on 27.12.2026 with a Business workspace: after these changes the sign-in on the iPhone worked and both models answered.

## What the problem looks like

- The sign-in ends with an error that points to: Global Admin Console → External access → All Open Source Software (OSS) → Use ChatGPT plan.
- The workspace already shows **Allowed**, but the text under **Use ChatGPT plan** says "Disabled by your organization". The organization level is still closed.

## What to allow

1. **Workspace.** External access → All Open Source Software (OSS) → **Use ChatGPT plan** → **Allowed**.
2. **Organization.** Open [admin.openai.com](https://admin.openai.com), switch from the workspace to the organization and open **External access** (the help pages place it under Tenant settings or Access):
   - **Enable Sign in with ChatGPT** is on;
   - if **Approved applications** limits the apps, OSS is among them;
   - All Open Source Software (OSS) → **Use ChatGPT plan** → **Allowed**.
3. **Limit for other apps.** Usage limits → ChatGPT plan → **Usage in other services** is above zero. Then Apply and Save changes.
4. **Check.** "Disabled by your organization" is gone. In Mia tap **Continue with ChatGPT** again and choose the right workspace.

Step 1 was seen on screen. Steps 2 and 3 follow OpenAI's help pages, so names in the console may differ slightly.

## If it still fails

- Only a **global admin** can change the organization level. A workspace owner does not get this right automatically.
- The rule for OSS applies because Mia registers itself during the first sign-in and has no app page of its own at OpenAI.
- Fallback: sign in with a personal Plus or Pro account. The organization's rules should not apply to it. Not tested.

## Usage and switching it off

- Usage: [chatgpt.com/settings/usage](https://chatgpt.com/settings/usage).
- Close access for all such apps: set the same **Use ChatGPT plan** option for OSS back to not allowed.
- Sign out on the phone: Settings → Sign out.

## Sources

- [Sign in with ChatGPT](https://help.openai.com/en/articles/20001410-sign-in-with-chatgpt)
- [Using your ChatGPT plan in other apps and sites](https://help.openai.com/en/articles/20001542-using-your-chatgpt-plan-in-other-apps-and-sites)
- [Global Admin Console](https://help.openai.com/en/articles/12289294-admin-portal)
