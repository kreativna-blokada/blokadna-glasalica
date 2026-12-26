#!/usr/bin/env python3
# -*- coding: utf-8 -*-
#title          : ZmAI_releaser.py
#description    : Generate, pack and publish new dialogues in one run.
#author         : Zeljko Vulovic
#version        : 1.0
#usage          : python3 ZmAI_releaser.py [--per-pair <n> | --level <n>] [--fast] [--live]
#note           : Can be run from any directory. Commits and pushes only after the review question.
#python_version :
#====================================================================================================
"""Generate, pack and publish new dialogues in one run.

generate   ZmAI_updater.py adds the new dialogues to content/
review     the new and changed dialogues are listed, and the run goes on only when answered with y
pack       scramble_dialogues.py makes dialogues_content.bin, copied to the themes that share it
publish    only the dialogue files are committed, the current branch is pushed, and the packed files
	go to the dialogues-test branch, read by debug builds

With --level <n>, only the stops and personalities with fewer than n dialogues get new ones, until each has n.
With --per-pair 0 and no changed dialogues, the committed files go to dialogues-test as they are.
With --live, the tested dialogues-test is copied to dialogues-live, read by released builds, and nothing else runs.
If the default dialogues changed, they are also committed to main, read by versions 1.1.0 to 1.2.1.

Nothing is packed, committed or pushed before the review question is answered with y.
"""
import argparse
import os
import shutil
import signal
import subprocess
import sys
import tempfile
from pathlib import Path

def main():
	try:
		# initialize program and retrieve arguments from command line
		this = This()

		program = Program(this._dialogues_folder, this._per_pair, this._level, this._fast, this._live)
		program.execute()
	except Failure as error:
		sys.exit(str(error))
	except (KeyboardInterrupt, EOFError):
		sys.exit('\nStopped')

class This():

	# initialize program
	def __init__(self):
		args = self.__get_arguments()

		self._per_pair = args.per_pair
		self._level = args.level
		self._fast = args.fast
		self._live = args.live
		self._dialogues_folder = Path(__file__).resolve().parent

	# get command line arguments
	def __get_arguments(self):
		parser = argparse.ArgumentParser(conflict_handler='resolve')
		amount = parser.add_mutually_exclusive_group()
		amount.add_argument('--per-pair', type=int, default=1, help="usage: --per-pair int, new dialogues per stop and personality, 0 only packs and publishes changed files, for example: --per-pair 2")
		amount.add_argument('--level', type=int, help="usage: --level int, total dialogues each stop and personality should have, only the missing ones are added, for example: --level 5")
		parser.add_argument('--fast', action='store_true', help="usage: --fast, shorter pauses between ZmAI requests")
		parser.add_argument('--live', action='store_true', help="usage: --live, only copy the tested dialogues to the released builds, and the default ones to main")

		# pack arguments
		args = parser.parse_args()
		if args.level is not None and args.level < 1:
			parser.error('--level must be 1 or more')

		return args

class Failure(Exception):
	"""A problem that stops the run."""

class Program():

	# initialize settings
	def __init__(self, dialogues_folder, per_pair, level, fast, live):
		self.__per_pair = per_pair
		self.__level = level
		self.__fast = fast
		self.__live = live
		self.__content_folder = dialogues_folder / 'content'
		self.__repository = Repository(dialogues_folder)
		self.__generator = Generator(dialogues_folder)
		self.__packer = Packer(dialogues_folder)

	# execute program
	def execute(self):
		if self.__live:
			self.__confirm('Copy the tested dialogues to the released builds, and the default ones to main?', 'Stopped, nothing published')
			self.__repository.publish_live()
			return

		if self.__per_pair > 0:
			self.__generator.generate(self.__per_pair, self.__level, self.__fast)

		changes = self.__repository.find_changes(self.__content_folder)
		if not changes:
			if self.__per_pair > 0:
				raise Failure('No new or changed dialogues, nothing to publish')
			self.__confirm('No changed dialogues. Publish the committed ones to the debug builds?', 'Stopped, nothing published')
			self.__repository.publish_test()
			return

		branch = self.__repository.get_branch()
		self.__review(changes, branch)
		message = self.__ask_message(branch)

		packed_paths = self.__packer.pack()
		self.__repository.publish([self.__content_folder, *packed_paths], branch, message)
		self.__repository.publish_test()

	# list the changed dialogues and stop unless the user approves them
	def __review(self, changes, branch):
		print('\nNew or changed dialogues:\n%s\n\nReview them in %s' % (changes, self.__content_folder))
		self.__confirm('Pack, commit and push them to %s and the debug builds?' % branch,
			'Stopped, the dialogues stay in content/; continue later with --per-pair 0')

	# stop unless the user answers with y
	def __confirm(self, question, refusal):
		if input('%s [y/N] ' % question).strip().lower() != 'y':
			raise Failure(refusal)

	# ask for the commit message, with a default one
	def __ask_message(self, branch):
		default = '[%s] New dialogues added' % branch

		return input('Commit message (Enter for "%s"): ' % default).strip() or default

class Repository():

	# initialize settings
	def __init__(self, folder):
		self.__folder = folder
		self.__remote = 'origin'
		# read by debug and by released builds, both hold only the packed files
		self.__test_branch = 'dialogues-test'
		self.__live_branch = 'dialogues-live'
		# read by versions 1.1.0 to 1.2.1, which know only the default dialogues
		self.__old_branch = 'main'

	# run git in the dialogues folder and return its output
	def out(self, *args, stdin='', env=None):
		process = subprocess.run(['git', '-C', str(self.__folder), *args], input=stdin,
			env=dict(os.environ, **(env or {})), capture_output=True, text=True)
		if process.returncode:
			raise Failure('git %s failed: %s' % (args[0], (process.stderr or process.stdout).strip()))

		return process.stdout.rstrip()

	# list the new and changed files of a folder
	def find_changes(self, folder):
		return self.out('status', '--short', '--untracked-files=all', '--', str(folder))

	# get the current branch
	def get_branch(self):
		return self.out('branch', '--show-current')

	# commit only the given paths, whatever else is changed or staged, and push the current branch
	def publish(self, paths, branch, message):
		paths = [str(path) for path in paths]
		self.out('add', '--', *paths)
		self.out('commit', '-m', message, '--', *paths)
		if subprocess.run(['git', '-C', str(self.__folder), 'push']).returncode:
			raise Failure('Committed, but the push failed; run git push again')

		print('Pushed to %s' % branch)

	# publish the committed packed files to the debug builds
	def publish_test(self):
		tree = self.__write_tree()
		parent = self.__fetch(self.__test_branch)
		if parent and self.out('rev-parse', '%s^{tree}' % parent) == tree:
			print('%s is already up to date' % self.__test_branch)
			return
		commit = self.out('commit-tree', tree, *(['-p', parent] if parent else []), '-m', '[%s] Dialogues updated' % self.__test_branch)
		self.__push(commit, self.__test_branch)
		print('Debug builds get the dialogues now; after testing, run with --live for released builds')

	# publish the tested files to the released builds
	def publish_live(self):
		commit = self.__fetch(self.__test_branch)
		if not commit:
			raise Failure('No %s branch on GitHub, publish there first' % self.__test_branch)
		self.__push(commit, self.__live_branch)
		print('Released builds get the dialogues now')
		self.__publish_old(commit)

	# commit the tested default dialogues to main when they differ, leaving its other files as they are
	def __publish_old(self, tested_commit):
		parent = self.__fetch(self.__old_branch)
		if not parent:
			raise Failure('No %s branch on GitHub, versions 1.1.0 to 1.2.1 did not get the dialogues' % self.__old_branch)
		path = self.out('rev-parse', '--show-prefix') + 'dialogues_content.bin'
		blob = self.out('rev-parse', '%s:dialogues_content.bin' % tested_commit)
		if self.out('ls-tree', '--full-tree', '--object-only', parent, '--', path) == blob:
			print('Default dialogues on %s are already up to date' % self.__old_branch)
			return

		with tempfile.TemporaryDirectory(prefix='ZmAI-releaser-') as folder:
			env = {'GIT_INDEX_FILE': os.path.join(folder, 'index')}
			self.out('read-tree', parent, env=env)
			self.out('update-index', '-z', '--index-info', stdin='100644 blob %s\t%s\0' % (blob, path), env=env)
			tree = self.out('write-tree', env=env)
		commit = self.out('commit-tree', tree, '-p', parent, '-m', '[%s] Default dialogues updated' % self.__old_branch)
		# without --force, so a newer commit on main is never replaced
		self.out('push', '--quiet', self.__remote, '%s:refs/heads/%s' % (commit, self.__old_branch))
		print('Pushed to %s, versions 1.1.0 to 1.2.1 get the default dialogues now' % self.__old_branch)

	# write a tree of only the packed files, placed as the game expects them, and return its id
	def __write_tree(self):
		# paths are relative to the dialogues folder; the theme 6 symlink (mode 120000) is not read by the game
		entries = [entry for entry in self.out('ls-tree', '-r', '-z', 'HEAD', '--', 'dialogues_content.bin', 'themes').split('\0')
			if entry.endswith('dialogues_content.bin') and not entry.startswith('120000')]
		with tempfile.TemporaryDirectory(prefix='ZmAI-releaser-') as folder:
			env = {'GIT_INDEX_FILE': os.path.join(folder, 'index')}
			self.out('update-index', '-z', '--index-info', stdin=''.join(entry + '\0' for entry in entries), env=env)

			return self.out('write-tree', env=env)

	# fetch a branch and return its commit, empty when it is not on GitHub
	def __fetch(self, branch):
		ref = 'refs/heads/%s' % branch
		if not self.out('ls-remote', self.__remote, ref):
			return ''
		self.out('fetch', '--quiet', self.__remote, ref)

		return self.out('rev-parse', 'FETCH_HEAD')

	# push a commit to a branch, replacing what it holds, as the README commands do
	def __push(self, commit, branch):
		self.out('push', '--quiet', '--force', self.__remote, '%s:refs/heads/%s' % (commit, branch))
		print('Pushed to %s' % branch)

class Generator():

	# initialize settings
	def __init__(self, dialogues_folder):
		self.__updater_path = dialogues_folder / 'ZmAI_updater.py'

	# run ZmAI_updater.py
	def generate(self, per_pair, level, fast):
		amount = ['--level', str(level)] if level else ['--per-pair', str(per_pair)]
		command = [sys.executable, str(self.__updater_path), *amount]
		if fast:
			command.append('--fast')

		# Ctrl+C reaches only the updater, which then saves its finished dialogues
		process = subprocess.Popen(command)
		handler = signal.signal(signal.SIGINT, signal.SIG_IGN)
		code = process.wait()
		signal.signal(signal.SIGINT, handler)
		if code:
			raise Failure('%s failed, nothing packed or published' % self.__updater_path.name)

class Packer():

	# initialize settings
	def __init__(self, dialogues_folder):
		self.__scrambler_path = dialogues_folder / 'scramble_dialogues.py'
		self.__default_path = dialogues_folder / 'dialogues_content.bin'
		self.__themes_folder = dialogues_folder / 'themes'

	# scramble the dialogues, copy them to the themes that share them, and return the written files
	def pack(self):
		theme_paths = self.__find_shared()
		if subprocess.run([sys.executable, str(self.__scrambler_path)]).returncode:
			raise Failure('Packing failed, nothing committed')

		for path in theme_paths:
			shutil.copyfile(self.__default_path, path)
		print('Copied to %d themes' % len(theme_paths))

		return [self.__default_path, *theme_paths]

	# find the theme files that match the default one, without symlinks and themes with their own dialogues
	def __find_shared(self):
		default_content = self.__default_path.read_bytes()
		theme_paths = []
		for path in sorted(self.__themes_folder.glob('theme-*/dialogues_content.bin')):
			if path.is_symlink():
				continue
			if path.read_bytes() == default_content:
				theme_paths.append(path)
			else:
				print('%s has its own dialogues, left unchanged' % path.parent.name)

		return theme_paths

# running the module (the source file) as the main program
if __name__ == '__main__':
	main()
