package Illuminate::Validation::Validator;
use strict;
use warnings;
use Carp 'croak';
use Illuminate::Http::Exception;

my %RULES = (
    required => sub { defined $_[0] },
    string   => sub { !ref $_[0] },
    numeric  => sub { $_[0] =~ /^-?(?:\d+\.?\d*|\.\d+)$/ },
    integer  => sub { $_[0] =~ /^-?\d+$/ },
    email    => sub { $_[0] =~ /^[^@\s]+@[^@\s]+\.[^@\s]+$/ },
    min      => sub { _size(@_[0, 1]) >= $_[2] },
    max      => sub { _size(@_[0, 1]) <= $_[2] },
    in       => sub { my ($value, undef, @options) = @_; grep { $_ eq $value } @options },
    unique   => sub {
        my ($value, $context, $table, $column) = @_;
        require Illuminate::Support::Helpers;
        !Illuminate::Support::Helpers::app('db')->table($table)->where($column // $context->{field}, $value)->exists;
    },
);

my %MESSAGES = (
    required => 'The :attribute field is required.',
    string   => 'The :attribute field must be a string.',
    numeric  => 'The :attribute field must be a number.',
    integer  => 'The :attribute field must be an integer.',
    email    => 'The :attribute field must be a valid email address.',
    min      => 'The :attribute field must be at least :arg.',
    max      => 'The :attribute field must not be greater than :arg.',
    in       => 'The selected :attribute is invalid.',
    unique   => 'The :attribute has already been taken.',
);

# Returns only the fields that have rules; throws a 422 carrying every field's first error.
sub validate {
    my ($class, $data, $rules) = @_;
    my (%errors, %validated);
    for my $field (sort keys %$rules) {
        my @rules = ref $rules->{$field} ? @{ $rules->{$field} } : split /\|/, $rules->{$field};
        my $value = $data->{$field};
        $value = undef if defined $value && !ref $value && $value eq '';
        my $context = { field => $field, numeric => scalar grep { /^(?:numeric|integer)$/ } @rules };

        for my $rule (@rules) {
            my ($name, $args) = split /:/, $rule, 2;
            my $check = $RULES{$name} or croak "Unknown validation rule [$name]";
            next if !defined $value && $name ne 'required';
            next if $check->($value, $context, split /,/, $args // '');
            my $message = $MESSAGES{$name};
            $message =~ s/:attribute/$field =~ tr{_}{ }r/e;
            $message =~ s/:arg/$args/;
            push @{ $errors{$field} }, $message;
            last;
        }
        $validated{$field} = $value if exists $data->{$field};
    }
    Illuminate::Http::Exception->throw(status => 422, message => 'The given data was invalid.', errors => \%errors) if %errors;
    return \%validated;
}

sub _size {
    my ($value, $context) = @_;
    return ref $value eq 'ARRAY' ? scalar @$value : $context->{numeric} ? $value : length $value;
}

1;
