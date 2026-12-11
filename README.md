# Ram-Altman (macOS)

**A bash script that writes to Sam Altman once a day to report the RAM he missed.**

macOS port of the original [Ram-Altman](https://github.com/IainKay/ram-altman).

[![Website: ram-altman.lol](https://img.shields.io/badge/website-ram--altman.lol-0f5a43)](https://ram-altman.lol)
![Emails: 1 per day](https://img.shields.io/badge/emails-1%20per%20day-blue)
![Works on macOS](https://img.shields.io/badge/works%20on-macOS-black)

There is RAM in your Mac. Just sitting there. Being personal.

Sam Altman once called that “quite terrible” from a global allocation perspective. This script politely emails him about it — at most once a day.

## Quick start (30 seconds)

```bash
git clone https://github.com/jjmoc1214-plus/ram-altman-mac.git
cd ram-altman-mac
chmod +x ram-altman.sh

./ram-altman.sh --status     # your real RAM numbers
./ram-altman.sh --dry-run    # preview a joke email (no sending)
```

That’s it for trying it. No config required.

## Make it run automatically

```bash
./ram-altman.sh --setup
```

It will ask for:

1. Recipient email  
2. Your From address  
3. Optional name  
4. Whether to install a launchd job (checks every 5 minutes, emails at most once per day)

Config is saved to `~/.config/ram-altman/config`.

### Useful commands

| Command | What it does |
|--------|----------------|
| `./ram-altman.sh --status` | Show current RAM |
| `./ram-altman.sh --dry-run` | Preview email, send nothing |
| `./ram-altman.sh --setup` | Interactive config + optional auto-run |
| `./ram-altman.sh --install` | Install launchd job only |
| `./ram-altman.sh --uninstall` | Remove launchd job |
| `./ram-altman.sh` | Log + send if due |

## Sending real emails

You need a working outbound mail command on the Mac:

```bash
brew install msmtp   # recommended
# then set up ~/.msmtprc with your SMTP details
```

`sendmail` or the system `mail` command also work if you already have them.

**Please be a good neighbour:** one email a day is a joke; thousands is not. Use your own real address, and stop if asked.

## How “available” is calculated

```text
available ≈ (free + inactive + speculative + purgeable) pages × page size
used = total physical RAM − available
```

Same idea as Linux `MemAvailable`: memory the system can give to new programs without swapping.

## FAQ

**Does this help the DRAM shortage?** No.  
**Is it serious?** The memory math is. The emails aren’t.  
**Linux?** Use the original: https://github.com/IainKay/ram-altman  
**See sample emails without installing?** https://ram-altman.lol

## License

Unlicense — free as in unallocated.
