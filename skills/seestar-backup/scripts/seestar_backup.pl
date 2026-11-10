#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Long qw(GetOptions);
use File::Find;
use File::Path qw(make_path);
use File::Copy qw(copy);
use File::Temp qw(tempfile);
use File::Basename qw(dirname);
use Cwd qw(abs_path);
use Digest::SHA;
use JSON::PP;
use Encode qw(encode decode FB_CROAK LEAVE_SRC);
use IO::Handle;
use Fcntl qw(:flock);
use POSIX qw(strftime);

my ($source,$dest,$mode,$delete,$maxgb,$help)=(undef,undef,'inspect',0,0,0);
my $batchmib=512;my @only;
GetOptions('source=s'=>\$source,'destination=s'=>\$dest,'mode=s'=>\$mode,
 'delete-verified'=>\$delete,'max-gb=f'=>\$maxgb,'batch-mib=i'=>\$batchmib,
 'only=s@'=>\@only,'help'=>\$help) or die "Use --help\n";
if($help){print <<'HELP';exit 0;}
Usage: perl seestar_backup.pl --source PATH --destination PATH
       [--mode inspect|backup|verify] [--delete-verified]
       [--only Lunar_video] [--max-gb 15] [--batch-mib 512]
inspect: read-only inventory. backup: rsync + SHA-256 verification.
verify: check existing backups without copying. --delete-verified permits
removal of matching MyWorks originals only. Destination must already exist.
Pause by creating DESTINATION/STOP-SEESTAR-BACKUP; remove it to resume.
HELP
$|=1;
die "Require --source and --destination\n" unless defined $source && defined $dest;
die "Invalid mode/options\n" unless $mode=~/\A(?:inspect|backup|verify)\z/ && $batchmib>0 && $maxgb>=0 && !($mode eq 'inspect' && $delete);
$source=abs_path($source)//die "Source not found\n";
$dest=abs_path($dest)//die "Destination not found; confirm/create archive explicitly\n";
die "Source/destination must be separate existing directories\n" unless -d $source && -d $dest && $source ne $dest && index("$dest/","$source/")!=0 && index("$source/","$dest/")!=0;
die "Not a Seestar capture volume (MyWorks missing or symlink)\n" unless -d "$source/MyWorks" && !-l "$source/MyWorks";
for(@only){die "--only must name one MyWorks subfolder\n" if m{[/\x00\n]} || $_ eq '.' || $_ eq '..' || /^\./;die "Subfolder missing: $_\n" unless -d "$source/MyWorks/$_" && !-l "$source/MyWorks/$_";}
my (@files,@extra);my @roots=@only ? map{"MyWorks/$_"}@only : grep{-d "$source/$_"}qw(MyWorks darklibrary batch_stack_tmp);
opendir my $top,$source or die $!;
@extra=sort grep{!/^\./ && $_ ne 'MyWorks' && $_ ne 'darklibrary' && $_ ne 'batch_stack_tmp'}readdir $top;closedir $top;
sub signature {my($p)=@_;my @s=lstat($p);die "Not a regular file: $p\n" unless @s && -f _ && !-l _;return [@s[0,1,7,9,10]];}
sub same {join(':',@{$_[0]}) eq join(':',@{$_[1]})}
for my $root(@roots){
 die "Source root is symlink: $root\n" if -l "$source/$root";
 find({no_chdir=>1,preprocess=>sub{sort grep{!/^\./}@_},wanted=>sub{
  die "Unexpected symlink: $File::Find::name\n" if -l $_;
  return unless -f $_;my $rel=substr($File::Find::name,length($source)+1);
  push @files,{relative=>$rel,size=>(signature($File::Find::name))->[2]};
 }},"$source/$root");
}
@files=sort{$a->{relative} cmp $b->{relative}}@files;
my $total=0;$total+=$_->{size} for @files;
printf "INVENTORY: %d files, %.2f GB; extra top-level items: %s\n",scalar(@files),$total/1e9,join(', ',@extra)||'none';
exit 0 if $mode eq 'inspect';
die "Inspect unexpected top-level content before proceeding: @extra\n" if @extra && !@only;
open my $lock,'>>',"$dest/.seestar-backup.lock" or die $!;
flock($lock,LOCK_EX|LOCK_NB) or die "Another backup is active\n";
my $json=JSON::PP->new->utf8;my $stop=0;
$SIG{INT}=sub{$stop=1};$SIG{TERM}=sub{$stop=1};
my $stopfile="$dest/STOP-SEESTAR-BACKUP";
sub stopping {$stop || -e $stopfile}
my $run=strftime('%Y%m%d-%H%M%S',localtime)."-$$";
my ($checked,$checkedbytes,$removed,$removedbytes,$unverified,$selected)=(0,0,0,0,0,0);
my ($log,$listpath);my %done;my $saved_reports=0;
sub safe_dest {
 my($rel)=@_;die "Unsafe relative path\n" if $rel=~m{(?:\A|/)\.\.(?:/|\z)} || $rel=~m{\A/};
 my $p=$dest;for my $part(split '/',$rel){$p.="/$part";die "Destination symlink: $p\n" if -l $p;}return $p;
}
sub event {
 my($r)=@_;$r->{run}=$run;$r->{time}=strftime('%Y-%m-%dT%H:%M:%S%z',localtime);
 print $log $json->encode($r)."\n" or die "Write receipt: $!";
 $log->flush or die $!;$log->sync or die "Sync receipt: $!";
}
sub textpath {decode('UTF-8',$_[0],FB_CROAK|LEAVE_SRC)}
sub status {
 my($state)=@_;
 if(!$saved_reports){
  for my $name(qw(BACKUP-STATUS.md REMAINING-VERIFICATION.md)){my $old=safe_dest($name);next unless -f $old;my $archive=safe_dest(".seestar-previous/$run/reports/$name");make_path(dirname($archive));copy($old,$archive) or die $!;}
  $saved_reports=1;
 }
 my $path="$dest/BACKUP-STATUS.md";
 die "Status target is a symlink\n" if -l $path;
 my($out,$tmp)=tempfile('.seestar-status-XXXXXX',DIR=>$dest,UNLINK=>0);
 binmode $out,':encoding(UTF-8)';
 print $out "# Seestar backup status\n\nUpdated: ".strftime('%Y-%m-%d %H:%M:%S %Z',localtime)."\n\n$state\n\nThis run: $checked files verified (".sprintf('%.2f',$checkedbytes/1e9)." GB); $removed originals removed (".sprintf('%.2f',$removedbytes/1e9)." GB). $unverified files lacked matching backup copies.\n\nThis run's inventory: ".scalar(@files)." files (".sprintf('%.2f',$total/1e9)." GB). Selected: $selected files. Older archive copies and historical verification logs are retained. SHA-256 receipts and deletion events are in .seestar-backup-events.jsonl. Replaced copies are retained under .seestar-previous.\n\nMyWorks folders, calibration, temporary folders and operating-system metadata are retained on the device. Local verification does not confirm completion of iCloud upload.\n";
 close $out or die $!;rename $tmp,$path or die $!;
 my $pending=safe_dest("REMAINING-VERIFICATION.md");
 my($pf,$pt)=tempfile(".seestar-pending-XXXXXX",DIR=>$dest,UNLINK=>0);binmode $pf,":encoding(UTF-8)";
 print $pf "# Remaining Seestar verification\n\n$state\n\nPaths below are relative to the archive. They are current source files still awaiting successful verification in this run. Destination-only historical archive files are retained and are outside this list.\n\n";
 for my $f(@files){next if $done{$f->{relative}};my $r=textpath($f->{relative});$r=~s/\n/\\n/g;print $pf "- [ ] `$r`\n";}
 close $pf or die $!;rename $pt,$pending or die $!;
}
sub digest {my($p)=@_;open my $f,'<',$p or die "Read $p: $!";binmode $f;my $h=Digest::SHA->new(256)->addfile($f)->hexdigest;close $f;return $h;}
sub verify_file {
 my($f)=@_;return if stopping();my $rel=$f->{relative};my $s="$source/$rel";my $d=safe_dest($rel);
 my $ss=signature($s);my $ds=(-f $d && !-l $d)?signature($d):undef;
 if(!$ds || $ss->[2]!=$ds->[2]){$unverified++;event({event=>'unverified',relative=>textpath($rel),reason=>'missing or wrong-size backup'});die "Backup missing/size mismatch: $rel\n" if $mode eq 'backup';return;}
 my $sh=digest($s);return if stopping();my $dh=digest($d);return if stopping();
 die "Files changed during verification: $rel\n" unless same($ss,signature($s)) && same($ds,signature($d));
 if($sh ne $dh){$unverified++;event({event=>'unverified',relative=>textpath($rel),reason=>'checksum mismatch'});die "Checksum mismatch: $rel; originals retained\n";}
 event({event=>'verified',relative=>textpath($rel),bytes=>$ss->[2],sha256=>$sh,source_signature=>$ss,destination_signature=>$ds});
 open my $durable,"<",$d or die $!;$durable->sync or die "Cannot sync backup: $!";close $durable;
 $checked++;$checkedbytes+=$ss->[2];$done{$rel}=1;
 if($delete && $rel=~m{\AMyWorks/} && !stopping()){
  die "Source disappeared or changed before delete: $rel\n" unless same($ss,signature($s));
  die "Backup changed before delete: $rel\n" unless same($ds,signature(safe_dest($rel)));
  unlink $s or die "Delete verified source: $rel: $!";
  event({event=>'source_deleted',relative=>textpath($rel),bytes=>$ss->[2]});$removed++;$removedbytes+=$ss->[2];
 }
}
sub batch {
 my($items)=@_;return if !@$items || stopping();
 if($mode eq 'backup'){
  my($fh,$path)=tempfile('seestar-list-XXXXXX',TMPDIR=>1,UNLINK=>0);$listpath=$path;binmode $fh;
  for my $f(@$items){safe_dest($f->{relative});print $fh "$f->{relative}\0" or die $!;}close $fh or die $!;
  printf "COPY: %d files\n",scalar(@$items);
  my $code=system('/usr/bin/rsync','-rt','--modify-window=1','--from0',"--files-from=$path",'--partial-dir=.rsync-partial','--backup',"--backup-dir=$dest/.seestar-previous/$run","$source/","$dest/");
  unlink $path;$listpath=undef;
  return if stopping();die "rsync failed: $code; no further cleanup\n" if $code!=0;
 }
 for my $f(@$items){last if stopping();verify_file($f);}
 printf "PROGRESS: %d verified, %.2f GB verified, %.2f GB cleared\n",$checked,$checkedbytes/1e9,$removedbytes/1e9;
 status(stopping()?'Paused. Resume by removing STOP-SEESTAR-BACKUP when requested.':'In progress.');
}
my $ok=eval {
 my $logpath="$dest/.seestar-backup-events.jsonl";die "Log target is a symlink\n" if -l $logpath;
 if(-s $logpath){open my $r,'<',$logpath or die $!;seek($r,-1,2) or die $!;read($r,my $last,1);close $r;die "Receipt log has an incomplete tail; preserve and repair before resuming\n" if $last ne "\n";}
 open $log,'>>',$logpath or die $!;binmode $log;$log->autoflush(1);
 die "History directory is a symlink\n" if -l "$dest/.seestar-previous";
 status('Starting.');event({event=>'run_started',mode=>$mode,delete_verified=>$delete?JSON::PP::true:JSON::PP::false});
 my(@batch,$batchbytes);$batchbytes=0;my $limit=$maxgb*1e9;my $picked=0;
 for my $f(@files){last if stopping() || ($limit && $picked >= $limit);
  if(@batch && $batchbytes+$f->{size}>$batchmib*1024*1024){batch(\@batch);@batch=();$batchbytes=0;last if stopping();}
  push @batch,$f;$batchbytes+=$f->{size};$picked+=$f->{size};$selected++;
 }
 batch(\@batch) unless stopping();
 my $state=stopping()?'Paused. Previously recorded progress is retained.':($selected<@files?'Selected batch complete; more source files remain.':'Selected scope complete.');
 event({event=>'run_finished',state=>$state,verified_files=>$checked,deleted_files=>$removed});status($state);print "$state\n";1;
};
if(!$ok){my $err=$@||'Unknown failure';unlink $listpath if defined $listpath;eval{status("Stopped on error. Originals without verified deletion records are retained. Error: ".textpath($err));};die $err;}
exit(stopping()?130:($unverified?2:0));
