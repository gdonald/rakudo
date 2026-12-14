use lib <t/packages/Test-Helpers>;
use Test;
use Test::Helpers;

plan 6;

# A call site that has already called a sub or a multi must see a wrap
# applied to it afterwards.

{
    my $calls = 0;
    my sub value { 'some value' }
    my sub run   { value() }
    run;
    &value.wrap(sub { $calls++; callsame });
    run;
    is $calls, 1, 'a sub called once before its first wrap goes through the wrapper';
}

{
    (temp %*ENV)<MVM_SPESH_BLOCKING MVM_SPESH_NODELAY> = 1, 1;
    is-run ｢
        my $calls = 0;
        my sub value { 'some value' }
        my sub run   { value() }
        run() for ^10_000;
        &value.wrap(sub { $calls++; callsame });
        run();
        print $calls;
    ｣, :out<1>,
        'a specialized call site of a sub goes through a wrap made after it was specialized';
}

{
    my $calls = 0;
    my proto sub kind(|) {*}
    my multi sub kind(Int $) { 'integer' }
    my multi sub kind(Str $) { 'string' }
    my sub run { kind(42) }
    run;
    &kind.candidates[0].wrap(sub (|c) { $calls++; callsame });
    run;
    is $calls, 1, 'a multi candidate called once before its first wrap goes through the wrapper';
}

{
    (temp %*ENV)<MVM_SPESH_BLOCKING MVM_SPESH_NODELAY> = 1, 1;
    is-run ｢
        my $calls = 0;
        my proto sub kind(|) {*}
        my multi sub kind(Int $) { 'integer' }
        my multi sub kind(Str $) { 'string' }
        my sub run { kind(42) }
        run() for ^10_000;
        &kind.candidates[0].wrap(sub (|c) { $calls++; callsame });
        run();
        print $calls;
    ｣, :out<1>,
        'a specialized call site of a multi goes through a wrap of the candidate made after it was specialized';
}

{
    my $calls = 0;
    my proto sub kind(|) {*}
    my multi sub kind(Int $) { 'integer' }
    my multi sub kind(Str $) { 'string' }
    my sub run { kind(42) }
    run;
    &kind.wrap(sub (|c) { $calls++; callsame });
    run;
    is $calls, 1, 'a proto called once before its first wrap goes through the wrapper';
}

{
    my $calls = 0;
    my sub value { 'some value' }
    my sub run   { value() }
    run;
    my $handle = &value.wrap(sub { $calls++; callsame });
    run;
    &value.unwrap($handle);
    run;
    is $calls, 1, 'a sub unwrapped after a call through its wrapper is called without the wrapper';
}
