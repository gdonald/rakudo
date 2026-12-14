use lib <t/packages/Test-Helpers>;
use Test;
use Test::Helpers;

plan 7;

# A method call site that has already dispatched to a method must see a
# wrap applied to that method afterwards.

{
    my $calls = 0;
    my class Example {
        method value { 'some value' }
        method run   { self.value }
    }
    Example.run;
    Example.^find_method('value').wrap(method { $calls++; callsame });
    Example.run;
    is $calls, 1, 'a call site used once before the wrap goes through the wrapper';
}

{
    my $calls = 0;
    my class Example {
        method value { 'some value' }
        method run   { self.value }
    }
    Example.run;
    Example.^find_method('value').wrap(method { $calls++; callsame });
    is Example.run, 'some value', 'the wrapper passes on the return value';
}

{
    my $calls = 0;
    my class Example {
        method value { 'some value' }
    }
    for ^3 -> $iteration {
        Example.value;
        Example.^find_method('value').wrap(method { $calls++; callsame })
            if $iteration == 0;
    }
    is $calls, 2, 'a call site in a running loop goes through a wrap made in that loop';
}

my $hot-call-site = ｢
    my $calls = 0;
    my class Example {
        method value { 'some value' }
        method run   { self.value }
    }
    Example.run for ^10_000;
    Example.^find_method('value').wrap(method { $calls++; callsame });
    Example.run;
    print $calls;
｣;

{
    (temp %*ENV)<MVM_SPESH_BLOCKING MVM_SPESH_NODELAY> = 1, 1;
    is-run $hot-call-site, :out<1>,
        'a specialized call site goes through a wrap made after it was specialized';
}

{
    (temp %*ENV)<MVM_SPESH_DISABLE> = 1;
    is-run $hot-call-site, :out<1>,
        'a call site used many times goes through the wrapper with spesh disabled';
}

{
    (temp %*ENV)<MVM_SPESH_INLINE_DISABLE MVM_SPESH_BLOCKING MVM_SPESH_NODELAY> = 1, 1, 1;
    is-run $hot-call-site, :out<1>,
        'a specialized call site without inlining goes through a wrap made after it was specialized';
}

{
    (temp %*ENV)<MVM_SPESH_BLOCKING MVM_SPESH_NODELAY> = 1, 1;
    is-run ｢
        my $calls = 0;
        my class Example {
            method value { 'some value' }
        }
        for ^20_000 -> $iteration {
            Example.value;
            Example.^find_method('value').wrap(method { $calls++; callsame })
                if $iteration == 10_000;
        }
        print $calls;
    ｣, :out<9999>,
        'a specialized loop goes through a wrap made inside that loop';
}
