use lib <t/packages/Test-Helpers>;
use Test;
use Test::Helpers;

plan 15;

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

{
    my $spesh-log = $*TMPDIR.add("wrap-respecialize-$*PID.log");
    LEAVE $spesh-log.unlink;
    (temp %*ENV)<MVM_SPESH_BLOCKING MVM_SPESH_LOG> = 1, ~$spesh-log;
    run $*EXECUTABLE, '-e', ｢
        sub respecialize-target($number, $wrap) {
            if $wrap {
                for ^9 -> $round {
                    my &closure = sub { $round };
                    &closure.wrap(sub { callsame });
                }
            }
            $number + 1
        }
        respecialize-target($_, False) for ^10_000;
        respecialize-target(0, True);
        respecialize-target($_, False) for ^10_000;
    ｣;
    cmp-ok $spesh-log.slurp.comb(/"Specialization of 'respecialize-target'"/).elems, '>=', 2,
        'a frame on the call stack during 9 first wraps is specialized again';
}

{
    my $calls = 0;
    my class Example {
        method !value { 'some value' }
        method run    { self!value }
    }
    Example.run;
    Example.^find_private_method('value').wrap(method { $calls++; callsame });
    Example.run;
    is $calls, 1, 'a private method call site used once before the wrap goes through the wrapper';
}

{
    my $calls = 0;
    my class Example {
        method value { 'some value' }
        method run   { self.?value }
    }
    Example.run;
    Example.^find_method('value').wrap(method { $calls++; callsame });
    Example.run;
    is $calls, 1, 'a .? call site used once before the wrap goes through the wrapper';
}

{
    my $calls = 0;
    my class Example {
        method value { 'some value' }
        method run($name) { self."$name"() }
    }
    Example.run('value');
    Example.^find_method('value').wrap(method { $calls++; callsame });
    Example.run('value');
    is $calls, 1, 'a call site with a method name in a variable goes through a wrap made after it was used';
}

{
    my $calls = 0;
    my class Parent {
        method value { 'some value' }
    }
    my class Child is Parent {
        method run { self.value }
    }
    Child.run;
    Parent.^find_method('value').wrap(method { $calls++; callsame });
    Child.run;
    is $calls, 1, 'a call through a subclass goes through a wrap of the parent method made after the call';
}

{
    my $calls = 0;
    my class Example {
        method value { 'some value' }
        method run   { self.value }
    }
    Example.run;
    my $handle = Example.^find_method('value').wrap(method { $calls++; callsame });
    Example.run;
    Example.^find_method('value').unwrap($handle);
    Example.run;
    is $calls, 1, 'a method unwrapped after a call through its wrapper is called without the wrapper';
}

{
    my sub unrelated { 'unrelated' }
    my class Parent {
        method value { 'parent value' }
    }
    my class Child is Parent {
        method value {
            &unrelated.wrap(sub { callsame });
            callsame
        }
    }
    is Child.value, 'parent value', 'callsame after a first wrap in the same method reaches the parent method';
}

{
    my $spesh-log = $*TMPDIR.add("wrap-discard-cap-$*PID.log");
    LEAVE $spesh-log.unlink;
    (temp %*ENV)<MVM_SPESH_BLOCKING MVM_SPESH_LOG> = 1, ~$spesh-log;
    run $*EXECUTABLE, '-e', ｢
        sub capped-target($number) { $number + 1 }
        for ^12 -> $round {
            capped-target($_) for ^10_000;
            my &closure = sub { $round };
            &closure.wrap(sub { callsame });
        }
    ｣;
    is $spesh-log.slurp.comb(/"Specialization of 'capped-target'"/).elems, 8,
        'a frame is specialized 8 times, then no longer after its 8th discard';
}
