package Illuminate::View::Blade;
use strict;
use warnings;
use Carp 'croak';
use Illuminate::Container;

my %CACHE;

my $TOKEN = qr/
      \{\{--.*?--\}\}
    | \{!!\s*(?<raw>.+?)\s*!!\}
    | \{\{\s*(?<echo>.+?)\s*\}\}
    | \@php\b(?<php>.*?)\@endphp
    | \@(?<directive>if|elseif|unless|foreach|for|while|section|yield|extends|include)\s*(?<args>\((?:[^()]++|(?&args))*\))
    | \@(?<bare>else|endif|endunless|endforeach|endfor|endwhile|endsection)\b
/xs;

sub render {
    my ($class, $name, $data) = @_;
    $data ||= {};
    my ($out, $parent, $sections) = $class->_compiled($name, $data)->($data);
    while (defined $parent) {
        ($out, $parent, $sections) = $class->_compiled($parent, $data)->({ %$data, __sections => $sections });
    }
    return $out;
}

sub _compiled {
    my ($class, $name, $data) = @_;
    (my $relative = $name) =~ s{\.}{/}g;
    my $file  = Illuminate::Container->get_instance->base_path('resources', 'views', "$relative.blade.html");
    my $mtime = (stat $file)[9] // croak "View [$name] not found.";
    my @vars  = sort grep { /^[A-Za-z_]\w*$/ && !/^__/ } keys %$data;
    my $key   = join "\0", $file, @vars;
    return $CACHE{$key}[1] if $CACHE{$key} && $CACHE{$key}[0] == $mtime;

    open my $fh, '<:encoding(UTF-8)', $file or croak "View [$name] not readable: $!";
    my $source = do { local $/; <$fh> };
    $CACHE{$key} = [ $mtime, $class->compile($source, \@vars, $file) ];
    return $CACHE{$key}[1];
}

# Compiles a template into a sub taking the data hash; each key in @$vars becomes a lexical $var.
sub compile {
    my ($class, $source, $vars, $file) = @_;
    $file //= 'template';
    my @__text;
    my $code = '';
    my $pos  = 0;
    while ($source =~ /$TOKEN/g) {
        my %m = %+;
        my ($start, $end) = ($-[0], $+[0]);
        if ($start > $pos) {
            push @__text, substr($source, $pos, $start - $pos);
            $code .= "\$__out .= \$__text[$#__text];\n";
        }
        $pos = $end;
        my $line = 1 + (substr($source, 0, $start) =~ tr/\n//);
        $code .= qq{#line $line "$file"\n}
            . (defined $m{raw}       ? "\$__out .= do { $m{raw} } // '';\n"
            :  defined $m{echo}      ? "\$__out .= Illuminate::Support::Helpers::e(do { $m{echo} });\n"
            :  defined $m{php}       ? "$m{php};\n"
            :  defined $m{directive} ? _directive($m{directive}, substr($m{args}, 1, -1))
            :  defined $m{bare}      ? _directive($m{bare})
            :                          '');
    }
    if ($pos < length $source) {
        push @__text, substr($source, $pos);
        $code .= "\$__out .= \$__text[$#__text];\n";
    }

    my $prelude = join '', map { "my \$$_ = \$__data->{$_};\n" } @{ $vars || [] };
    my $sub = eval "package Illuminate::View::Compiled;\nuse strict;\nuse warnings;\nno warnings 'uninitialized';\n"
        . "sub {\nmy (\$__data) = \@_;\nmy (\$__out, \$__extends) = ('');\n"
        . "my \$__sections = { %{ \$__data->{__sections} || {} } };\n"
        . "$prelude$code\nreturn (\$__out, \$__extends, \$__sections);\n}"
        or croak "Error compiling view [$file]: $@";
    return $sub;
}

sub _directive {
    my ($name, $args) = @_;
    return "if ($args) {\n"      if $name eq 'if';
    return "} elsif ($args) {\n" if $name eq 'elseif';
    return "unless ($args) {\n"  if $name eq 'unless';
    return "for ($args) {\n"     if $name eq 'for';
    return "while ($args) {\n"   if $name eq 'while';
    return "} else {\n"          if $name eq 'else';
    return "\$__out };\n"        if $name eq 'endsection';
    return "}\n"                 if $name =~ /^end/;

    if ($name eq 'foreach') {
        my ($list, $var) = $args =~ /^\s*(.+?)\s+as\s+(\$\w+)\s*$/s or croak "Invalid \@foreach($args)";
        return "for my $var (\@{ $list }) {\n";
    }

    my ($view, $extra) = $args =~ /^\s*('[^']*'|"[^"]*")\s*(?:,(.*))?$/s or croak "Invalid \@$name($args)";
    return "\$__extends = $view;\n" if $name eq 'extends';
    return "\$__out .= \$__sections->{$view} // Illuminate::Support::Helpers::e(" . ($extra // "''") . ");\n"
        if $name eq 'yield';
    return "\$__out .= Illuminate::View::Blade->render($view, { %\$__data, %{ " . ($extra // '{}') . " } });\n"
        if $name eq 'include';
    # Sections use //= so a child's section survives its layout's default.
    return defined $extra
        ? "\$__sections->{$view} //= Illuminate::Support::Helpers::e($extra);\n"
        : "\$__sections->{$view} //= do { my \$__out = '';\n";
}

package Illuminate::View::Compiled;
use Illuminate::Support::Helpers;

1;
