import json,re,sys,os
S={
"SignIn":[("title","Meet Mia"),("message","Mia answers with the models included in your ChatGPT plan. Sign in to connect it."),("button","Continue with ChatGPT"),("working","Waiting for ChatGPT…"),("browserDone","You are signed in. Returning to Mia…")],
"Plan":[("title","You're using your ChatGPT plan"),("message","Requests from Mia count towards your ChatGPT plan. You can review usage and set a limit for this app in ChatGPT settings."),("confirm","Got it"),("inUse","Using ChatGPT plan"),("manage","Manage usage")],
"Chat":[("title","Mia"),("empty","Ask Mia something"),("emptyMessage","Choose Fast for quick requests or Expert for a real conversation."),("field","Message"),("send","Send"),("stop","Stop"),("stopped","Stopped"),("thinking","Thinking"),("clear","New conversation"),("settings","Settings"),("model","Model")],
"Role":[("fast","Fast"),("expert","Expert")],
"Effort":[("title","Thinking"),("low","Light"),("medium","Medium"),("high","High")],
"Language":[("title","Conversation language"),("russian","Russian"),("english","English"),("footer","Mia listens and answers in this language.")],
"Persona":[("title","Assistant"),("footer","These files are sent to OpenAI with every request. Do not keep passwords in them."),("soul","How the assistant behaves and speaks"),("identity","Who the assistant is and who you are"),("memory","Facts to always remember"),("soulTitle","SOUL"),("identityTitle","IDENTITY"),("memoryTitle","MEMORY"),("original","Default"),("reset","Restore default"),("resetQuestion","Replace your text with the default one?"),("failed","The file could not be saved")],
"Settings":[("title","Settings"),("account","ChatGPT account"),("signOut","Sign out"),("signOutQuestion","Sign out of ChatGPT?"),("cancel","Cancel"),("unconfirmed","Signed out on this phone"),("unconfirmedMessage","ChatGPT did not confirm it. To be sure, disconnect Mia in ChatGPT settings."),("ok","OK"),("models","Models"),("reload","Reload models"),("requests","Recent requests"),("noRequests","No requests yet"),("firstText","First words"),("total","Total"),("failed","Failed"),("done","Done")],
"Voices":[("title","Voice"),("system","Apple voice"),("systemDetail","Built in, no download"),("full","Pokka"),("mini","Pokka Mini"),("languages","Russian, English"),("download","Download"),("resume","Continue download"),("pause","Pause"),("retry","Try again"),("delete","Delete"),("deleteQuestion","Delete this voice from the phone?"),("hint","Uses this voice and plays a sample"),("mobileData","Download over mobile data"),("speakTyped","Speak answers to typed messages"),("credits","Pokka 1.0 by bgub, Apache-2.0. The Russian voice is based on Google FLEURS-R recordings, CC BY 4.0."),("network","The download stopped. Check the internet and try again."),("needsWiFi","Connect to Wi-Fi or allow mobile data below."),("noSpace","There is not enough space on the phone."),("damaged","The file did not arrive correctly. Try again.")],
"Failure":[("declined","ChatGPT access was not allowed. Try again when you are ready."),("planUse","You are signed in, but plan use was not allowed. Sign in again and allow it."),("identity","The answer from ChatGPT could not be verified, so it was not used. Try again."),("otherAccount","This is a different ChatGPT account from the one Mia is registered with."),("listener","The sign-in page could not be opened. Try again."),("network","No connection to OpenAI. Check the internet and try again."),("signedOut","The sign-in has expired. Sign in again."),("limit","Usage limit reached. Review your plan or the limit for Mia in ChatGPT settings."),("notEligible","This ChatGPT account cannot be used in other apps."),("unavailable","ChatGPT is not available right now. Try again in a minute."),("noModel","No models are available for this account."),("interrupted","The answer was cut off. Try again.")],
}
def low(n):return n[0].lower()+n[1:]
out=['import Foundation','','/// Type-safe access to `Localizable.xcstrings`. UI code reads strings only through this enum.','/// Keep it in sync with the catalog; `StringsTests` checks every key.','nonisolated enum Strings {']
cat={}
for i,(g,xs) in enumerate(S.items()):
  if i:out.append('')
  out.append(f'  enum {g} {{')
  for j,(k,v) in enumerate(xs):
    key=f'{low(g)}.{k}';cat[key]=v
    if j:out.append('')
    line=f'    static var {k}: String {{ String(localized: "{key}", defaultValue: "{v}") }}'
    if len(line)<=120:out.append(line)
    else:
      out+= [f'    static var {k}: String {{','      String(',f'        localized: "{key}",']
      d=f'        defaultValue: "{v}")'
      if len(d)<=120:out.append(d)
      else:
        c=v.rfind(' ',0,85)+1
        out+=['        defaultValue: """',f'          {v[:c]}\\',f'          {v[c:]}','          """)']
      out.append('    }')
  if g=='Failure':
    out+=['','    static func server(_ detail: String) -> String {','      String(localized: "failure.server", defaultValue: "ChatGPT answered with an error: \\(detail)")','    }']
    cat['failure.server']='ChatGPT answered with an error: %@'
  out.append('  }')
out.append('}')
open('Mia/Resources/Strings.swift','w').write('\n'.join(out)+'\n')
json.dump({"sourceLanguage":"en","strings":{k:{"extractionState":"manual","localizations":{"en":{"stringUnit":{"state":"translated","value":v}}}} for k,v in sorted(cat.items())},"version":"1.0"},open('Mia/Resources/Localizable.xcstrings','w'),indent=2,ensure_ascii=False)
keys=sorted(cat);t='import Foundation\nimport Testing\n\n@testable import Mia\n\nstruct StringsTests {\n  /// Every key used by `Strings`. The catalog must contain exactly these.\n  private static let keys: Set = [\n'
l='   '
for k in keys:
  if len(l)+len(k)+4>112:t+=l+'\n';l='   '
  l+=f' "{k}",'
t+=l+'\n  ]\n\n  @Test func catalogHasExactlyTheseKeys() throws {\n    let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings"))\n    let table = try #require(NSDictionary(contentsOf: url) as? [String: String])\n\n    #expect(Set(table.keys) == Self.keys)\n    #expect(table.values.allSatisfy { !$0.isEmpty })\n  }\n}\n'
open('MiaTests/StringsTests.swift','w').write(t)
