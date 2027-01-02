# irori-notion-calendar

A plugin for [irori](https://github.com/SeitaHigashi/irori) that shows the events of a Notion database in irori's
calendar, and lets an AI search and write them. It has no island element or panel of its own.

Needs an irori with calendar plugins (the version after 0.20).

## Set up

1. Create an integration at <https://www.notion.so/my-integrations> and connect the database to it. To let the AI add
   or change events, give it the *Insert content* and *Update content* capabilities.
2. Switch the plugin on in irori Settings › Plugins and open its page: enter the token, the database ID and the names
   of the date and title properties.

The token is kept in your keyring (`service irori-notion-calendar`); without a keyring, the plugin reads
`~/.config/qs/notion-token`. If you used irori's built-in Notion calendar, irori moves your settings and token over by itself.

With Nix: `programs.irori.plugins = [ irori-notion-calendar.packages.${pkgs.system}.default ];`

## AI tools

| Tool | Does | Default |
|---|---|---|
| `notion-calendar.search_events` | Search the database by words and dates | Auto |
| `notion-calendar.add_event` | Add an event | Ask |
| `notion-calendar.update_event` | Change an event's title, date or time (only pages of this database) | Ask |

`irori.calendar_events` (irori's own) lists what the calendar shows.

## Power

It syncs every 1 to 60 minutes (5 by default). In irori's low battery mode with "Pause calendar sync", only when the
calendar is opened.

## Develop

```sh
nix develop
qsdev up                    # VM with this checkout at ~/.config/irori/plugins/notion-calendar
qsdev enable notion-calendar # first boot / fresh guest disk
qsdev reload                # after editing QML (9p does not forward inotify)
plugin-lint                 # irori's plugin components check + qmllint syntax check
```

`tools/mock-api.py` runs on the host (`python3` is in the dev shell); in the VM set
`pluginSettings.notion-calendar.apiBase` to `http://10.0.2.2:8788` and the token to `test`.
