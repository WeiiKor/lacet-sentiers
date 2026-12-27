#!/usr/bin/perl
# Fabrique nos fichiers de sentiers à partir de données OpenStreetMap (© OpenStreetMap, licence ODbL).
# Usage : perl sentiers.pl entree.opl dossier [ouest,sud,est,nord] [code] [nom du pays]
# Entrée : fichier OPL fait par osmium (chemins avec positions, puis relations), ou réponse JSON d'Overpass. Sortie : dossier/9/x/y.json et dossier/index.json.
use strict; use warnings; use utf8; use Encode qw(decode_utf8); use File::Path 'make_path'; use POSIX 'floor';
my ($in, $out, $box, $code, $pays) = @ARGV; my $Z = 9; my $N = 2 ** $Z; my $PI = 3.14159265358979; my @B = $box ? split /,/, $box : ();
my %NET = (iwn => 0, icn => 0, nwn => 1, ncn => 1, rwn => 2, rcn => 2); my %COL = map { $_ => 1 } qw(red blue green yellow orange purple brown black white);
sub tx { floor(($_[0] + 180) / 360 * $N) } sub ty { my $r = $_[0] * $PI / 180; floor((1 - log(sin($r) / cos($r) + 1 / cos($r)) / $PI) / 2 * $N) }
sub un { my $s = shift; $s =~ s/\\u([0-9a-fA-F]{4})/chr hex $1/ge; $s =~ s/\\(["\\\/])/$1/g; $s =~ s/\\[a-z]/ /g; $s }
sub js { my $s = shift; $s =~ s/([\\"])/\\$1/g; $s =~ s/[\x00-\x1f]/ /g; "\"$s\"" }
# Tracé allégé : écart maximal de 6 mètres.
sub simple { my $p = shift; return $p if @$p < 3; my @k = (0) x @$p; $k[0] = $k[-1] = 1; my @s = ([0, $#$p]); my $c = cos($p->[0][1] * $PI / 180) * 111320;
  while (my $q = pop @s) { my ($a, $b) = @$q; my ($m, $i) = (0); my ($ax, $ay) = ($p->[$a][0] * $c, $p->[$a][1] * 110574); my ($dx, $dy) = ($p->[$b][0] * $c - $ax, $p->[$b][1] * 110574 - $ay); my $l = $dx * $dx + $dy * $dy;
    for my $j ($a + 1 .. $b - 1) { my ($x, $y) = ($p->[$j][0] * $c - $ax, $p->[$j][1] * 110574 - $ay); my $t = $l ? ($x * $dx + $y * $dy) / $l : 0; $t = $t < 0 ? 0 : $t > 1 ? 1 : $t; my $d = ($x - $t * $dx) ** 2 + ($y - $t * $dy) ** 2; ($m, $i) = ($d, $j) if $d > $m; }
    if ($m > 36) { $k[$i] = 1; push @s, [$a, $i], [$i, $b]; } }
  [map { $p->[$_] } grep { $k[$_] } 0 .. $#$p] }
sub enc { my ($o, $px, $py) = ('', 0, 0); for my $q (@{$_[0]}) { my ($x, $y) = (floor($q->[0] * 1e5 + .5), floor($q->[1] * 1e5 + .5)); for my $v ($y - $py, $x - $px) { my $u = $v < 0 ? -2 * $v - 1 : 2 * $v; while ($u >= 32) { $o .= chr((32 | ($u & 31)) + 63); $u >>= 5; } $o .= chr($u + 63); } ($px, $py) = ($x, $y); } $o }
sub len { my ($p, $l) = ($_[0], 0); for (1 .. $#$p) { my $c = cos($p->[$_][1] * $PI / 180) * 111320; $l += sqrt((($p->[$_][0] - $p->[$_ - 1][0]) * $c) ** 2 + (($p->[$_][1] - $p->[$_ - 1][1]) * 110574) ** 2); } $l }
my (%tile, %plain, %seen, $r, @way, $wid, $lat, $n, $named); $n = $named = 0;
sub flush_way { if ($r && @way > 1) { push @{$r->{w}}, [$wid, [@way]]; } @way = (); }
sub done { flush_way(); my $x = $r or return; $r = undef; my $t = $x->{t}; return unless $x->{w} && ($t->{route} // '') =~ /^(hiking|foot|walking|bicycle|mtb)$/; $n++;
  my $kind = $1 eq 'bicycle' ? 1 : $1 eq 'mtb' ? 2 : 0; my $net = $NET{$t->{network} // ''} // 3; my ($c) = ($t->{'osmc:symbol'} // $t->{colour} // '') =~ /^([a-z]+)/; $c = '' unless $c && $COL{$c};
  my $name = $t->{name} // ''; my $ref = $t->{ref} // ''; my $km = 0; $km += len($_->[1]) for @{$x->{w}};
  my $mark = "$name $ref" =~ /\bGR(P|T)?\b|\bGR\s?\d|Grande Randonn|GR de Pays/i ? 1 : 0; # marques de la FFRandonnée
  my $show = ($name || $ref) && ($km > 1500 || $net < 3); $named++ if $show;
  for my $w (@{$x->{w}}) { my ($id, $p) = @$w; my $key = "$kind/$id"; next if !$show && $seen{$key}++; $seen{$key} = 1 if $show; $p = simple($p); my ($cur, $k) = ([]);
    for my $i (0 .. $#$p - 1) { my $q = tx($p->[$i][0]) . '/' . ty($p->[$i][1]); if (!defined $k || $q ne $k) { put($k, $x, $cur, $show, $name, $ref, $net, $kind, $c, $mark) if @$cur > 1; $cur = [$p->[$i]]; $k = $q; } push @$cur, $p->[$i + 1]; }
    put($k, $x, $cur, $show, $name, $ref, $net, $kind, $c, $mark) if @$cur > 1; } }
sub put { my ($k, $x, $p, $show, @m) = @_; if (@B) { my ($a, $b) = split m{/}, $k; my $lo = ($a + .5) / $N * 360 - 180; my $la = $p->[0][1]; return if $lo > -20 && $la > 30 && ($lo < $B[0] || $lo > $B[2] || $la < $B[1] - .4 || $la > $B[3] + .4); }
  if ($show) { my $e = $tile{$k}{$x->{id}} ||= { m => \@m, g => [] }; push @{$e->{g}}, $p; } else { push @{$plain{$k}{"$m[3]/$m[4]"}}, $p; } }
# Recolle les bouts qui se suivent, pour ne pas répéter les points communs.
sub join_up { my @o; for my $p (@{$_[0]}) { if (@o) { my $l = $o[-1]; my ($e, $a, $b) = ("@{$l->[-1]}", "@{$p->[0]}", "@{$p->[-1]}"); if ($e eq $a) { push @$l, @$p[1 .. $#$p]; next } if ($e eq $b) { my @r = reverse @$p; push @$l, @r[1 .. $#r]; next } if (@o == 1 || 1) { my $s = "@{$l->[0]}"; if ($s eq $a && !$l->[0][2]) { @$l = reverse @$l; push @$l, @$p[1 .. $#$p]; next } if ($s eq $b) { @$l = reverse @$l; my @r = reverse @$p; push @$l, @r[1 .. $#r]; next } } } push @o, [@$p]; } \@o }
open my $f, '<:raw', $in or die "$in : $!"; my $tags = 0;
if ($in =~ /\.opl$/) { my %w; my $opl = sub { my $x = decode_utf8(shift); $x =~ s{%([0-9a-fA-F]+)%}{chr hex $1}ge; $x };
  while (<$f>) { chomp; if (/^w(\d+) /) { my $i = $1; next unless /(?:^| )N(\S+)/; my $l = join ' ', map { /x(-?[\d.]+)y(-?[\d.]+)/ ? "$1,$2" : () } split /,/, $1; $w{$i} = $l if $l =~ / /; }
    elsif (/^r(\d+) /) { my $x = { id => $1, t => {}, w => [] }; my ($T) = /(?:^| )T(\S*)/; my ($M) = /(?:^| )M(\S*)/; for (split /,/, $T // '') { my ($k, $v) = split /=/, $_, 2; $x->{t}{$opl->($k)} = $opl->($v // ''); } next unless ($x->{t}{type} // '') eq 'route';
      for (split /,/, $M // '') { next unless /^w(\d+)\@/ && $w{$1}; push @{$x->{w}}, [$1, [map { [map { $_ + 0 } split /,/] } split / /, $w{$1}]]; } next unless @{$x->{w}}; $r = $x; @way = (); done(); } } }
else { while
 (<$f>) { if (/^  "type": "relation"/) { done(); $r = { t => {} }; $tags = 0; } elsif (!$r) { next } elsif (/^  "id": (\d+)/) { $r->{id} = $1 } elsif (/^  "tags": \{/) { flush_way(); $tags = 1 } elsif ($tags && /^    "([^"]+)": "((?:[^"\\]|\\.)*)"/) { $r->{t}{$1} = un(decode_utf8($2)) }
  elsif (/"type": "(way|node|relation)"/) { flush_way(); $wid = undef } elsif (/"ref": (\d+)/) { $wid = $1 } elsif (/"lat": ([-\d.]+), "lon": ([-\d.]+)/ && defined $wid) { push @way, [$2, $1] } elsif (/^\s+null/) { flush_way(); } } done(); }
 my ($files, $bytes) = (0, 0); my %all = (%tile, %plain); my @d = gmtime; my $day = sprintf '%04d-%02d-%02d', $d[5] + 1900, $d[4] + 1, $d[3];
for my $k (sort keys %all) { my ($x, $y) = split m{/}, $k; make_path("$out/$Z/$x"); my @s;
  for my $id (sort { $a <=> $b } keys %{$tile{$k} || {}}) { my $e = $tile{$k}{$id}; my ($name, $ref, $net, $kind, $c, $mark) = @{$e->{m}}; push @s, "[$id," . js($name) . ',' . js($ref) . ",$net,$kind," . js($c) . ",$mark,[" . join(',', map { js(enc($_)) } @{join_up($e->{g})}) . ']]'; }
  my @p; for my $q (sort keys %{$plain{$k} || {}}) { my ($kind, $c) = split m{/}, $q, 2; push @p, "[$kind," . js($c) . ',[' . join(',', map { js(enc($_)) } @{join_up($plain{$k}{$q})}) . ']]'; }
  my $o = "{\"d\":\"$day\",\"s\":[" . join(",\n", @s) . "],\"p\":[" . join(',', @p) . ']}'; open my $h, '>:utf8', "$out/$Z/$x/$y.json" or die $!; print $h $o; close $h; $files++; $bytes += -s "$out/$Z/$x/$y.json"; }
if ($code) { open my $h, '>:utf8', "$out/index.json" or die $!; my @c = sort keys %all; print $h "{\"d\":\"$day\",\"pays\":{" . js($code) . ":{\"nom\":" . js(decode_utf8($pays // $code)) . ",\"o\":$bytes,\"c\":[" . join(',', map { js($_) } @c) . "]}}}"; close $h; }
binmode STDOUT, ':utf8'; printf "%d relations, %d nommées, %d fichiers, %.1f Mo\n", $n, $named, $files, $bytes / 1e6;
