#!/usr/bin/perl
# Render the DNS status page (a standalone version of
# https://www.ntppool.org/dns.html) to a static HTML file.
#
# Environment:
#   POOL_DOMAIN        zone to check (default: pool.ntp.org)
#   DNSSTATUS_OUTPUT   output directory (default: /var/www/html/dnsstatus)
use strict;
use warnings;
use FindBin;
use lib "$FindBin::RealBin/../lib";
use File::Copy qw(copy);
use DateTime;
use Template;
use Time::Duration qw(duration);
use NP::Util::DNS;

my $base   = "$FindBin::RealBin/..";
my $output = $ENV{DNSSTATUS_OUTPUT} || '/var/www/html/dnsstatus';
-d $output or die "output directory '$output' does not exist\n";

my $pool_domain = NP::Util::DNS::pool_domain();
my ($master, $servers) = NP::Util::DNS::get_dns_info($pool_domain);

# the upstream template formats this with Template::Plugin::Time::Duration,
# which Debian doesn't package
for my $addr (map { @{$_->{addresses}} } @$servers) {
    my $status = $addr->{status} or next;
    $status->{up_text} = duration($status->{up}) if defined $status->{up};
}

my $tt = Template->new(
    INCLUDE_PATH => "$base/tpl",
    ENCODING     => 'utf8',
) or die Template->error, "\n";

my $tmp = "$output/index.html.tmp.$$";
$tt->process(
    'page.html',
    {   servers     => $servers,
        master      => $master,
        now         => DateTime->now,
        pool_domain => $pool_domain,
    },
    $tmp,
    {binmode => ':utf8'},
) or do { unlink $tmp; die "template error: ", $tt->error, "\n" };

chmod 0644, $tmp;
rename $tmp, "$output/index.html" or die "rename $tmp: $!\n";

# keep the stylesheet next to the page
my $css_src = "$base/static/dnsstatus.css";
my $css_dst = "$output/dnsstatus.css";
if (!-e $css_dst || (stat $css_src)[9] > (stat $css_dst)[9]) {
    copy($css_src, "$css_dst.tmp.$$") or die "copy $css_src: $!\n";
    chmod 0644, "$css_dst.tmp.$$";
    rename "$css_dst.tmp.$$", $css_dst or die "rename $css_dst: $!\n";
}
