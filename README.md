# Ram-Altman (macOS)

**A bash script that writes to Sam Altman once a day to report the RAM he missed — now on Mac.**

This is the macOS port of the original [Ram-Altman](https://github.com/IainKay/ram-altman) project.

[![Website: ram-altman.lol](https://img.shields.io/badge/website-ram--altman.lol-0f5a43)](https://ram-altman.lol)
![Global DRAM allocation: quite terrible](https://img.shields.io/badge/global%20DRAM%20allocation-quite%20terrible-red)
![Utilization: maybe 5%](https://img.shields.io/badge/utilization-maybe%205%25-orange)
![Emails: 1 per day](https://img.shields.io/badge/emails-1%20per%20day-blue)
![Works on macOS](https://img.shields.io/badge/works%20on-macOS-black)

There is RAM in your Mac. Right now. Just sitting there, in a *personal* computer, being personal.

You may have thought of this as "a computer working normally". On a recent episode of [Cheeky Pint](https://gizmodo.com/sam-altman-youre-completely-right-about-ram-im-sorry-for-the-confusion-heres-what-happened-2000835208), the CEO of OpenAI offered another view:

> "From a global allocation perspective, actually, it's quite terrible to have everybody have a bunch of the world's limited supply of DRAM sitting in their own computer"
>
> — Sam Altman

That RAM, he added, is ["being used maybe 5% of the time"](https://www.xda-developers.com/sam-altman-says-its-quite-terrible-that-people-have-ram-in-their-pcs-during-a-shortage/).

Which raised an obvious question for a certain kind of person: *surely someone should be monitoring this?*

So we wrote a script. If your machine has more than 10% of its RAM available, it sends one email a day to let Sam know. It seemed only fair. He can't fix the problem if nobody tells him where the RAM is.

## Features

- Tracks total, used and available RAM using macOS `vm_stat` + `sysctl`
- Treats free + inactive + speculative + purgeable pages as available (the closest practical equivalent to Linux `MemAvailable`)
- Sends at most one email per day, because we're hoarders, not animals
- Rotates 8 subject lines, 10 messages and 6 sign-offs
- Logs every sample to CSV
- Pure bash — no Homebrew required for the core script (only for optional `msmtp` if you want reliable outbound mail)

## A sample of today's correspondence

```text
Subject: You missed a spot

Hi Sam,

Please don't be alarmed, but there is 8.6 GiB of RAM on my desk that isn't in
a data centre. That's 56.2% of what's installed here, and as far as I can tell
it has no plans today.

Hoarding responsibly,
A concerned RAM owner

--
Sent automatically, at most once a day, by a small script on one Mac.
Reply if you'd like it to stop.
```

The figures are real. They come from your machine. That's the worrying part.

## What counts as "used"?

On macOS we approximate:

```text
available ≈ (Pages free + Pages inactive + Pages speculative + Pages purgeable) × page size
used = total physical RAM - available
```

This is the same spirit as Linux `MemAvailable`: memory the system can give to new programs without swapping. Wired and active pages count as used.

## Installation

You'll need macOS and bash (already present). For actually sending mail you need one of `sendmail`, `msmtp`, or the system `mail` command.

```bash
git clone https://github.com/jjmoc1214-plus/ram-altman-mac.git
cd ram-altman-mac
chmod +x ram-altman.sh

./ram-altman.sh --status    # see the evidence against you
./ram-altman.sh --dry-run   # preview an email without sending it
```

Example output:

```text
Total:      16.0 GiB
Used:       7.2 GiB
Available:  8.8 GiB (55.0%)
  Free:     0.4 GiB
  Reclaimable: 8.4 GiB
```

### Sending real emails

The easiest reliable option on macOS is [msmtp](https://marlam.de/msmtp/):

```bash
brew install msmtp
# then configure ~/.msmtprc with your SMTP settings
```

Set the required environment variables and add a launchd job or cron entry:

```bash
export RAM_ALTMAN_TO=recipient@example.com
export RAM_ALTMAN_FROM=you@example.com
export RAM_ALTMAN_FROM_NAME="Your Name"   # optional
```

**Cron example** (`crontab -e`):

```cron
RAM_ALTMAN_TO=recipient@example.com
RAM_ALTMAN_FROM=you@example.com
RAM_ALTMAN_FROM_NAME=Your Name

*/5 * * * * /path/to/ram-altman.sh
```

**launchd** is the more "Mac" way. Create `~/Library/LaunchAgents/com.ram-altman.plist` (adjust the paths):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.ram-altman</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>/path/to/ram-altman.sh</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict>
        <key>RAM_ALTMAN_TO</key>
        <string>recipient@example.com</string>
        <key>RAM_ALTMAN_FROM</key>
        <string>you@example.com</string>
        <key>RAM_ALTMAN_FROM_NAME</key>
        <string>Your Name</string>
    </dict>
    <key>StartInterval</key>
    <integer>300</integer>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
```

Then:

```bash
launchctl load ~/Library/LaunchAgents/com.ram-altman.plist
```

| Setting | What it does | Default |
| --- | --- | --- |
| `RAM_ALTMAN_TO` | Who receives the bad news | Required |
| `RAM_ALTMAN_FROM` | A real address you can send from | Required |
| `RAM_ALTMAN_FROM_NAME` | Your name, or your nom de RAM | Optional |
| `RAM_ALTMAN_THRESHOLD` | Email when available RAM is above this percentage | `10` |
| `RAM_ALTMAN_STATE_DIR` | Where the log and state files live | `~/.local/state/ram-altman` |

## Please be a good neighbour

One email a day from one person is a joke. Ten thousand of them is a denial-of-service attack with better material.

- **`--dry-run` is the best way to enjoy this.** It costs nothing and all the jokes are there.
- **This repo doesn't ship with anyone's email address,** and please don't add one.
- **Use your own real address.** No spoofing.
- **If anyone asks you to stop, stop.** The footer of every email promises this, so keep the promise.

## FAQ

**Does this help with the DRAM shortage?**  
No.

**Is this a serious tool?**  
The memory accounting is. The correspondence isn't.

**Does it work on Linux?**  
No — this is the macOS port. Use the original: https://github.com/IainKay/ram-altman

**Why is the threshold 10%?**  
Below that, your machine has suffered enough.

**Does running this use RAM?**  
Briefly. It's then returned to the global pool, which is more than can be said for the rest of us.

**Can I see it without installing anything?**  
Yes. [ram-altman.lol](https://ram-altman.lol) cycles through the real emails, with sample figures.

## In fairness to Sam

Altman has since [said the remarks were taken out of context](https://gizmodo.com/sam-altman-youre-completely-right-about-ram-im-sorry-for-the-confusion-heres-what-happened-2000835208), writing that he actually wants the world to have "tons of memory" and for people to put as much as they want in their computers. He briefly changed his display name on X to **Ram Altman**, which is objectively excellent and is where this project gets its name.

Besides, if he wants you to have so much RAM, then this script isn't a complaint at all. It's a daily progress report.

## License

Free as in unallocated. (Unlicense)
