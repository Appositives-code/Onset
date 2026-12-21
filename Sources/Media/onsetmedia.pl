use strict; use warnings; use DynaLoader;
my $lib = shift or die "usage: onsetmedia.pl <dylib>\n";
my $h = DynaLoader::dl_load_file($lib, 0) or die DynaLoader::dl_error();
my $s = DynaLoader::dl_find_symbol($h, "onset_media_run") or die DynaLoader::dl_error();
DynaLoader::dl_install_xsub("main::run", $s);
run();
