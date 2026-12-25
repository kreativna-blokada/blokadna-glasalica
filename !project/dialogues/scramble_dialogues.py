#!/usr/bin/env python3
# -*- coding: utf-8 -*-
#title          : scramble_dialogues.py
#description    : Scramble the voter dialogues into dialogues_content.bin.
#author         : Zeljko Vulovic
#version        : 1.0
#usage          : python3 scramble_dialogues.py
#note           : Can be run from any directory. Needs runtime_credentials.cfg.
#python_version :
#====================================================================================================
"""Scramble the voter dialogues into dialogues_content.bin.

content/voter_*.json    the dialogues to scramble, one per file
dialogues_content.bin   the scrambled content: SHA-256 checksum + JSON, XORed with the repeating key

dialogues_content.bin is built into the game and hosted online from the dialogues-live and dialogues-test branches.
Nothing is written when the scrambler key is missing or any dialogue is invalid.
"""
import argparse
import configparser
import hashlib
import json
import sys
import time
from pathlib import Path

def main():
	# initialize program and retrieve arguments from command line
	this = This()

	try:
		scrambler = Scrambler(this._project_folder)
		content = Content(this._dialogues_folder)

		dialogues = content.read()
		version = content.write(dialogues, scrambler)
	except Failure as error:
		sys.exit(str(error))

	print('Scrambled %d dialogues, version %d -> %s (publish it with ZmAI_releaser.py)' % (
		len(dialogues), version, content.get_scrambled_path()))

class This():

	# initialize program
	def __init__(self):
		self.__get_arguments()

		self._project_folder = Path(__file__).resolve().parents[2]
		self._dialogues_folder = self._project_folder / '!project/dialogues'

	# get command line arguments
	def __get_arguments(self):
		parser = argparse.ArgumentParser(conflict_handler='resolve')

		# pack arguments
		args = parser.parse_args()

		return args

class Failure(Exception):
	"""A problem that stops the run."""

class Scrambler():

	# initialize settings
	def __init__(self, project_folder):
		# gitignored, shared with DialogueScrambler._get_scrambler_key()
		self.__credentials_path = project_folder / 'runtime_credentials.cfg'
		self.__scrambler_key = self.__get_scrambler_key()

	# scramble the checksum and content with the repeating key
	def scramble(self, plain):
		checked = hashlib.sha256(plain).digest() + plain

		return bytes(byte ^ self.__scrambler_key[i % len(self.__scrambler_key)] for i, byte in enumerate(checked))

	# get the hashed scrambler key from the runtime credentials
	def __get_scrambler_key(self):
		credentials = configparser.ConfigParser(comment_prefixes=(';', '#'))
		if not credentials.read(self.__credentials_path, encoding='utf-8'):
			raise Failure('Missing %s, copy runtime_credentials.example.cfg and set the real values' % self.__credentials_path)

		# Godot ConfigFile strings are quoted
		passphrase = credentials.get('dialogues', 'scrambler_key', fallback='').strip().strip('"')
		if not passphrase:
			raise Failure('No dialogues/scrambler_key in %s' % self.__credentials_path)

		return hashlib.sha256(passphrase.encode('utf-8')).digest()

class Content():

	# initialize settings
	def __init__(self, dialogues_folder):
		self.__content_folder = dialogues_folder / 'content'
		self.__scrambled_path = dialogues_folder / 'dialogues_content.bin'

	# read and check every dialogue: {file stem: dialogue}
	def read(self):
		dialogues = {}
		for path in sorted(self.__content_folder.glob('voter_*.json')):
			try:
				dialogue = json.loads(path.read_text(encoding='utf-8-sig'))
			except json.JSONDecodeError as error:
				raise Failure('Invalid dialogue %s: %s' % (path.name, error))
			problem = self.__find_problem(dialogue)
			if problem:
				raise Failure('Invalid dialogue %s: %s' % (path.name, problem))
			dialogues[path.stem] = dialogue

		return dialogues

	# write the scrambled dialogues and return their version
	def write(self, dialogues, scrambler):
		version = int(time.time())
		content = json.dumps({'version': version, 'dialogues': dialogues}, ensure_ascii=False)
		self.__scrambled_path.write_bytes(scrambler.scramble(content.encode('utf-8')))

		return version

	# get the path of the scrambled content
	def get_scrambled_path(self):
		return self.__scrambled_path

	# find what is wrong with a dialogue, mirrors DialogTree.find_data_error
	def __find_problem(self, dialogue):
		if not isinstance(dialogue, dict):
			return 'not a JSON object'
		if not isinstance(dialogue.get('root'), dict):
			return 'missing "root" node'
		for node_id, node in dialogue.items():
			problem = self.__find_node_problem(node, dialogue)
			if problem:
				return 'node "%s" %s' % (node_id, problem)

		return ''

	# find what is wrong with one node
	def __find_node_problem(self, node, dialogue):
		if not isinstance(node, dict) or not isinstance(node.get('text'), str):
			return 'needs a "text" string'
		if 'choices' in node:
			choices = node['choices']
			if not isinstance(choices, list) or not choices:
				return 'has an empty or invalid "choices"'
			if not all(self.__is_choice(choice) for choice in choices):
				return 'has a choice without text, explanation or score'
			next_ids = [choice.get('next', '') for choice in choices]
		else:
			next_ids = [node.get('next', '')]
		for next_id in next_ids:
			if not isinstance(next_id, str) or (next_id and next_id not in dialogue):
				return 'points to unknown node "%s"' % (next_id,)

		return ''

	# check that a choice has its text, explanation and score
	def __is_choice(self, choice):
		if not isinstance(choice, dict):
			return False
		score = choice.get('score')

		return isinstance(choice.get('text'), str) and isinstance(choice.get('explanation'), str) \
			and isinstance(score, (int, float)) and not isinstance(score, bool)

# running the module (the source file) as the main program
if __name__ == '__main__':
	main()
