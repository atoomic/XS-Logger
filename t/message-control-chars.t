#!/bin/env perl

use strict;
use warnings;

use Test2::Bundle::Extended;
use Test2::Plugin::NoWarnings;

use File::Temp;

use XS::Logger;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::XSLogger qw{:all};

my $tmp     = File::Temp->newdir( 'DIR' => '/tmp', 'TEMPLATE' => 'xslogger-test.XXXXX' );
my $logfile = $tmp->dirname . '/control.log';
my $log     = XS::Logger->new( { path => $logfile, quiet => 1, color => 0 } );

my $forged = "bob\n[2026-12-08 00:00:00 +0000] INFO  1 [app] login ok user=admin\e]0;pwned\a\e[2J";

my @cases = (
    [ 'forged line in an argument', sub { $log->info( "login failed user=%s", $forged ) },
        'login failed user=bob\n[2026-12-08 00:00:00 +0000] INFO  1 [app] login ok user=admin\x1b]0;pwned\x07\x1b[2J' ],
    [ 'single argument',            sub { $log->info("a\r\nb") },              'a\r\nb' ],
    [ 'tab kept',                   sub { $log->info("a\tb") },                "a\tb" ],
    [ 'NUL and DEL',                sub { $log->info("a\0b\x7fc") },          'a\x00b\x7fc' ],
    [ 'one trailing newline',       sub { $log->info("end\n") },               'end' ],
    [ 'two trailing newlines',      sub { $log->info("end\n\n") },             'end\n' ],
    [ 'UTF-8 untouched',            sub { $log->info("caf\x{e9} \x{263a}") },  "caf\x{c3}\x{a9} \x{e2}\x{98}\x{ba}" ],
    [ 'C1 character',               sub { $log->info("a\x{9b}2J \x{85}b \x{263a}") }, 'a\x9b2J \x85b ' . "\x{e2}\x{98}\x{ba}" ],
    [ 'C1 byte, not UTF-8',         sub { $log->info("a\x9b2J \xe9") },           'a\x9b2J ' . "\xe9" ],
    [ 'UTF-8 bytes kept',           sub { $log->info("\xe2\x82\xac \xc2\xa0") },   "\xe2\x82\xac \xc2\xa0" ],
    [ 'function mode',              sub { local $XS::Logger::PATH_FILE = $logfile; XS::Logger::warn("x\ny") }, 'x\ny' ],
);

my $lines = 0;
foreach my $case (@cases) {
    my ( $name, $code, $expect ) = @$case;
    $code->();
    is count_lines($logfile), ++$lines, "$name: one call writes one line";
    like get_logfile_last_line($logfile), qr{ \Q$expect\E\n\z}, "$name: control characters escaped";
}

{
    local $0 = "app\n[2026-01-01 00:00:00 +0000] ERROR 1 [forged] injected\e[2J";
    $log->info("dollar0 test");
    is count_lines($logfile), ++$lines, '$0 with a newline: one call writes one line';
    like get_logfile_last_line($logfile), qr{ \[\Qapp\n[2026-01-01 00:00:00 +0000] ERROR 1 [forged] injected\x1b[2J\E\] dollar0 test\n\z},
        '$0 with a newline: control characters escaped';
}

done_testing;
