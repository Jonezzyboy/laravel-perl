package Illuminate;
use strict;
use warnings;
use Illuminate::Support::Helpers ();
use Illuminate::Support::Facades ();

our $VERSION = '0.1.0';

# `use Illuminate;` turns on strict and warnings and imports the global helpers.
sub import {
    strict->import;
    warnings->import;
    my $caller = caller;
    eval "package $caller; Illuminate::Support::Helpers->import; 1" or die $@;
}

1;
