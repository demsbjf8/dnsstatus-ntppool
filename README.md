# dnsstatus

A standalone version of the NTP Pool DNS status page
(https://www.ntppool.org/dns.html), derived from the NTP Pool's repository
(https://github.com/abh/ntppool), enhanced to include checks for IPv6 and TCP.

For every nameserver of `pool.ntp.org` (NS records plus the
`_geodns-servers.ntppool.net` SRV list), each IPv4 and IPv6 address gets:

- an SOA query over UDP and over TCP
- a query for the `_status` TXT record

The page shows the zone serial's age, each server's lag behind the freshest
server, and its reachability via UDP and TCP over the IP version(s) supported by
the server. 

The page is rendered to static HTML once a minute by cron. lighttpd only serves
files, and a reverse proxy can sit in front of it.

```
bin/render.pl              renders index.html (+ copies dnsstatus.css)
lib/NP/Util/DNS.pm         the checks (copied from the ntppool repo, Combust-free)
tpl/page.html              Template Toolkit page
static/dnsstatus.css       styling
lighttpd/50-dnsstatus.conf Cache-Control for /dnsstatus/
cron/dnsstatus             /etc/cron.d entry
```

## Host requirements

- Working IPv6 connectivity. Without it, every IPv6 row reports a failure.
- Outbound UDP **and** TCP port 53 to arbitrary addresses, not filtered or
  intercepted.
- A working resolver in `/etc/resolv.conf`.

## Configuration (environment variables)

| Variable           | Default                   |
|--------------------|---------------------------|
| `POOL_DOMAIN`      | `pool.ntp.org`            |
| `DNSSTATUS_OUTPUT` | `/var/www/html/dnsstatus` |

`POOL_DOMAIN` must be a zone apex that has its own NS and SOA records.
`2.pool.ntp.org` is not one: it has no NS records of its own, and its SOA
answer only comes back in the authority section.

## Install (as root)

```sh
apt install libnet-dns-perl libio-socket-ip-perl libjson-perl \
    libdatetime-perl libdatetime-format-duration-perl \
    libtemplate-perl libtime-duration-perl

useradd --system --no-create-home --shell /usr/sbin/nologin dnsstatus
install -d -o dnsstatus -g dnsstatus -m 0755 /var/www/html/dnsstatus /var/log/dnsstatus

cp -r /path/to/dnsstatus /opt/dnsstatus
chmod 0755 /opt/dnsstatus/bin/render.pl

# first run by hand; it should finish in well under 20 seconds
sudo -u dnsstatus /opt/dnsstatus/bin/render.pl

install -m 0644 /opt/dnsstatus/cron/dnsstatus /etc/cron.d/dnsstatus

install -m 0644 /opt/dnsstatus/lighttpd/50-dnsstatus.conf /etc/lighttpd/conf-available/
lighty-enable-mod dnsstatus
lighttpd -tt -f /etc/lighttpd/lighttpd.conf && systemctl reload lighttpd
```

Check: `curl -sI http://<lighttpd address>/dnsstatus/` should return `200` with
`Cache-Control: public, max-age=30, s-maxage=30`.

## Reverse proxy

Point the proxy at `http://<lighttpd address>/dnsstatus/`. For a dedicated
hostname, rewrite the path to `/dnsstatus/`. For example, with nginx:

```nginx
location / {
    proxy_pass http://192.168.132.234/dnsstatus/;
}
```

Let the proxy honour the `Cache-Control` header (or cache for at most 30 s).
The page reloads itself every 60 seconds.

## Other hosts

Repeat the install steps. To watch a different zone, put the variable in front
of the cron command:

```
* * * * * dnsstatus POOL_DOMAIN=example.org flock -n /tmp/dnsstatus.lock /opt/dnsstatus/bin/render.pl ...
```

## Differences from the upstream page

- It is a standalone HTML page with its own small stylesheet, instead of the
  site layout and Bootstrap.
- Server names are HTML-escaped.
- The unused `addr.version` block was dropped (nothing sets it).
- Uptime is formatted by `render.pl` with `Time::Duration`, because
  `Template::Plugin::Time::Duration` is not packaged in Debian.
