#!/usr/bin/env python3
# -*- coding: utf-8 -*-
#title          : ZmAI_updater.py
#description    : Add new ZmAI-written dialogues to content/, never changing existing ones.
#author         : Zeljko Vulovic
#version        : 1.0
#usage          : python3 ZmAI_updater.py [--per-pair <n> | --level <n>] [--fast]
#note           : Can be run from any directory. Needs network access. Commits nothing.
#python_version :
#====================================================================================================
"""Add new ZmAI-written dialogues to content/, never changing existing ones.

stage 1    ZmAI writes a dialogue without points, from the ZmAI_dialogues.md rules, the existing
	dialogues and Crta Q&A
stage 2    the dialogue goes back to ZmAI, which rates each answer by the severity of the violation
points     the levels turn into points at one fixed scale, the same across runs and as the existing content

Dialogues are added one voting stop and personality at a time. Everything sent to ZmAI is
worded in ZmAI_dialogues.md and ZmAI_prompts.md, this script only fills it in.

Prompts longer than one ZmAI message go out as numbered parts in one thread. Threads are kept
short: one compact sample, no rules samples, the rating in its own thread.

An incomplete or unusable ZmAI answer, or a message ZmAI refuses, is flagged in red and its pair
retried in a new thread. Dialogues earlier runs left untracked in git, and their rated drafts,
count toward --per-pair, so a new run continues from them.

--level <n> adds dialogues only to the pairs that have fewer than n, until each has n. Pairs with
n or more are left as they are.

The update question some dialogues open with, marked with skip_from_version, is ignored: it is not
sent to ZmAI and does not count toward the points. The files keep it.

--fast spaces ZmAI requests closer; its first ZmAI failure stops the run and restarts it at the
normal pace. --stop-order is set by that restart.
"""
import argparse
import difflib
import json
import os
import random
import re
import string
import subprocess
import sys
import time
import unicodedata
import urllib.error
import urllib.request
import urllib.robotparser
from html.parser import HTMLParser
from pathlib import Path

def main():
	# initialize program and retrieve arguments from command line
	this = This()

	program = Program(this._dialogues_folder, this._per_pair, this._level, this._fast, this._stop_order)
	program.execute()

class This():

	# initialize program
	def __init__(self):
		args = self.__get_arguments()

		self._per_pair = args.per_pair
		self._level = args.level
		self._fast = args.fast
		self._stop_order = args.stop_order
		self._dialogues_folder = Path(__file__).resolve().parent

	# get command line arguments
	def __get_arguments(self):
		parser = argparse.ArgumentParser(conflict_handler='resolve')
		amount = parser.add_mutually_exclusive_group()
		amount.add_argument('--per-pair', type=int, default=1, help="usage: --per-pair int, new dialogues per stop and personality, for example: --per-pair 2")
		amount.add_argument('--level', type=int, help="usage: --level int, total dialogues each stop and personality should have, only the missing ones are added, for example: --level 5")
		parser.add_argument('--fast', action='store_true', help="usage: --fast, ZmAI requests 10-15s apart instead of 40-60s, the first ZmAI failure restarts the run at the normal pace")
		parser.add_argument('--stop-order', default='', help="usage: --stop-order string, stops in run order, set by the --fast restart, for example: --stop-order 'Lamp,ID'")

		# pack arguments
		args = parser.parse_args()
		if args.level is not None and args.level < 1:
			parser.error('--level must be 1 or more')

		return args

class ServiceBlocked(Exception):
	"""A service that refuses or keeps failing, which stops asking it."""

class RequestBudgetExhausted(Exception):
	"""A service that got all the requests one run allows."""

class FastPaceBroken(Exception):
	"""A ZmAI failure at the --fast pace, which restarts the run at the normal one."""

class RefusedMessage(ValueError):
	"""A message ZmAI's filter rejected, named by its place in the pair."""

class UnusableAnswer(ValueError):
	"""A ZmAI answer that stays invalid after its correction."""

	# keep the raw answer for the failure banner
	def __init__(self, problem, answer_text):
		super().__init__(problem)
		self.answer_text = answer_text

class Program():

	# initialize settings
	def __init__(self, dialogues_folder, per_pair, level, fast, stop_order):
		self.__per_pair = per_pair
		self.__level = level
		self.__stop_order = stop_order
		self.__info_texts_path = dialogues_folder / 'info_texts.json'
		cache_folder = dialogues_folder / '.updater_cache'  # hidden, so Godot never imports it
		# info_texts.json keys of the stops holding dialogues; Box has none
		self.__stops = ['Lamp', 'ID', 'List', 'Spray', 'Ballot', 'Booth']
		# tries per pair before an unusable ZmAI answer skips it
		self.__pair_attempts = 3
		self.__restart_delay = 120.0

		# --fast pacing is more likely to be throttled or blocked
		min_delay, delay_jitter = (10.0, 5.0) if fast else (40.0, 20.0)
		self.__console = Console()
		self.__zmai_pacer = RequestPacer(self.__console, 'ZmAI', min_delay, delay_jitter, 85, fast)
		self.__crta = Crta(self.__console, RequestPacer(self.__console, 'crta.rs', 12.0, 8.0, 40), cache_folder / 'crta')
		self.__checker = DialogueChecker()
		self.__content = Content(self.__console, self.__checker, dialogues_folder)
		self.__prompts = Prompts(dialogues_folder)
		self.__scoring = Scoring(cache_folder / 'calibration.json')
		self.__drafts = Drafts(self.__content, self.__checker, self.__prompts, self.__scoring,
			ZmAI(self.__zmai_pacer, self.__prompts), cache_folder / 'drafts')

		self.__drafted_count = 0
		self.__failures = []

	# execute program
	def execute(self):
		self.__drafts.make_folder()
		dialogues = self.__content.read(report_unreadable=True)
		self.__prompts.read()
		self.__scoring.calibrate(dialogues, max(self.__prompts.get_levels()))
		stop_infos = json.loads(self.__info_texts_path.read_text(encoding='utf-8'))

		stop_order = self.__order_stops(dialogues)
		pairs = self.__list_missing_pairs(stop_order, dialogues) if self.__level else self.__list_pairs(stop_order)
		if self.__level and not pairs:
			print('Every stop and personality already has %d or more dialogues' % self.__level)
			self.__drafts.publish()
			return

		self.__crta.refresh()
		excerpts = self.__crta.collect_excerpts()

		progress = RunProgress(self.__console, self.__zmai_pacer, len(pairs),
			self.__estimate_requests(stop_infos, dialogues, excerpts))

		fast_pace_broken = False
		try:
			self.__draft_pairs(pairs, progress, stop_infos, dialogues, excerpts)
		except FastPaceBroken as reason:
			self.__console.print_failure('✗ Fast pace broke: %s\nStopping and restarting at the normal pace.' % reason)
			fast_pace_broken = True
		except (ServiceBlocked, RequestBudgetExhausted) as reason:
			self.__console.print_failure('✗ Stopped asking ZmAI: %s' % reason)
		except KeyboardInterrupt:
			print('\nInterrupted', file=sys.stderr)
		finally:
			self.__finish(progress)

		if fast_pace_broken:
			self.__restart(stop_order)

	# order the stops, fewest dialogues first, so a run cut short by the request budget still reaches every stop
	def __order_stops(self, dialogues):
		if self.__stop_order:
			return self.__stop_order.split(',')

		return sorted(self.__stops, key=lambda stop: sum('voter_%s_dialog_' % stop.lower() in name for name in dialogues))

	# list the stop and personality pairs to draft, in rounds over the stops
	def __list_pairs(self, stop_order):
		# rounds a pair already has from earlier untracked work are skipped, which also resumes the --fast restart
		earlier = self.__count_earlier()
		if earlier:
			print('Continuing from %d untracked dialogues of earlier runs: %s' % (sum(earlier.values()),
				', '.join('%s/%s %d' % (topic, personality, count) for (topic, personality), count in sorted(earlier.items()))))

		return [(stop, personality) for pair_round in range(self.__per_pair) for stop in stop_order
			for personality in self.__prompts.get_personalities()
			if pair_round >= earlier.get((stop.lower(), personality), 0)]

	# list the pairs that have fewer dialogues than --level, in rounds over the stops
	def __list_missing_pairs(self, stop_order, dialogues):
		# rated drafts of earlier runs count too, they are added to content/ at the end of this run
		finished, problems = self.__drafts.find_rated()
		if problems:
			self.__console.print_failure('✗ %d broken drafts of earlier runs not counted:\n  %s' % (len(problems), '\n  '.join(problems)))
		counts = {}
		for pair in [tuple(name.split('_')[1:4:2]) for name in dialogues] + finished:
			counts[pair] = counts.get(pair, 0) + 1

		pairs = [(stop, personality) for pair_round in range(self.__level) for stop in stop_order
			for personality in self.__prompts.get_personalities()
			if pair_round >= counts.get((stop.lower(), personality), 0)]
		if pairs:
			print('Leveling to %d per stop and personality, %d missing: %s' % (self.__level, len(pairs),
				', '.join('%s/%s %d' % (stop, personality, pairs.count((stop, personality))) for stop, personality in dict.fromkeys(pairs))))

		return pairs

	# count the finished dialogues of earlier runs per (topic, personality); broken ones are left untouched and drafted again
	def __count_earlier(self):
		counts, broken = {}, []
		for finished, problems in (self.__content.find_untracked(), self.__drafts.find_rated()):
			broken.extend(problems)
			for pair in finished:
				counts[pair] = counts.get(pair, 0) + 1
		if broken:
			self.__console.print_failure('✗ %d broken dialogues of earlier runs not counted, their pairs are drafted again:\n  %s' % (
				len(broken), '\n  '.join(broken)))

		return counts

	# estimate the ZmAI requests of one pair: the first pair's stage 1 parts plus rating one of its samples
	def __estimate_requests(self, stop_infos, dialogues, excerpts):
		stop, personality = self.__stops[0], self.__prompts.get_personalities()[0]
		samples, scenarios = self.__drafts.gather_context(stop.lower(), personality, dialogues)
		dialogue_prompt = self.__prompts.build_dialogue_prompt(stop_infos[stop], personality, samples, scenarios, excerpts[stop.lower()])
		rating_prompt = self.__prompts.build_rating_prompt(self.__prompts.remove_scores(next(iter(samples.values()), {})))

		return self.__prompts.count_messages(dialogue_prompt) + self.__prompts.count_messages(rating_prompt)

	# draft every pair in order
	def __draft_pairs(self, pairs, progress, stop_infos, dialogues, excerpts):
		for stop, personality in pairs:
			print(progress.describe_next_pair(stop, personality), flush=True)
			label = progress.label_pair(stop, personality)
			for attempt in range(1, self.__pair_attempts + 1):
				try:
					self.__drafted_count += self.__drafts.create(stop, stop_infos[stop], personality, dialogues, excerpts[stop.lower()])
					break
				except ValueError as error:
					self.__failures.append('%s, attempt %d/%d: %s' % (label, attempt, self.__pair_attempts, error))
					self.__console.print_failure('✗ FAILED %s' % self.__failures[-1], getattr(error, 'answer_text', ''))
					if attempt == self.__pair_attempts:
						self.__console.print_failure('✗ GAVE UP %s, skipped after %d attempts' % (label, self.__pair_attempts))
			progress.finish_pair()

	# publish the finished drafts and print the summary of the run
	def __finish(self, progress):
		published_count = self.__drafts.publish()
		print('Done in %s · ZmAI requests %d/%d · drafted %d · published %d' % (
			self.__console.format_duration(progress.get_elapsed()), self.__zmai_pacer.request_count,
			self.__zmai_pacer.max_requests, self.__drafted_count, published_count))
		if self.__failures:
			self.__console.print_failure('✗ %d failed attempts this run:\n  %s' % (len(self.__failures), '\n  '.join(self.__failures)))

	# replace this run with one at the normal pace
	def __restart(self, stop_order):
		self.__console.wait(self.__restart_delay, 'before restarting at the normal pace')
		print('Restarting at the normal pace, continuing from the untracked dialogues', flush=True)
		amount = ['--level', str(self.__level)] if self.__level else ['--per-pair', str(self.__per_pair)]
		os.execv(sys.executable, [sys.executable, __file__, *amount, '--stop-order', ','.join(stop_order)])

class Console():

	# initialize settings
	def __init__(self):
		# end of the raw ZmAI answer shown with a failure
		self.__answer_tail_chars = 300

	# format seconds as m:ss, or h:mm:ss from an hour up
	def format_duration(self, seconds):
		minutes, seconds = divmod(int(max(seconds, 0)), 60)
		hours, minutes = divmod(minutes, 60)

		return '%d:%02d:%02d' % (hours, minutes, seconds) if hours else '%d:%02d' % (minutes, seconds)

	# sleep with a countdown redrawn every second on a terminal, a single line otherwise
	def wait(self, seconds, reason):
		if not sys.stdout.isatty():
			print('  waiting %.0fs %s' % (seconds, reason), flush=True)
			time.sleep(seconds)
			return
		end = time.time() + seconds
		while (seconds_left := end - time.time()) > 0:
			print('\r\033[K  waiting %.0fs %s' % (seconds_left, reason), end='', flush=True)
			time.sleep(min(seconds_left, 1.0))
		print('\r\033[K', end='', flush=True)

	# print a red failure banner on stderr, with the end of the raw ZmAI answer when there is one
	def print_failure(self, text, answer_text=''):
		red, reset = ('\033[1;31m', '\033[0m') if sys.stderr.isatty() else ('', '')
		print('\n%s%s\n%s%s' % (red, '!' * 60, text, reset), file=sys.stderr)
		if answer_text:
			print('  answer ended with: …%s' % answer_text[-self.__answer_tail_chars:], file=sys.stderr)
		print('%s%s%s\n' % (red, '!' * 60, reset), file=sys.stderr, flush=True)

class RequestPacer():

	# initialize settings
	def __init__(self, console, service, min_delay, delay_jitter, max_requests, fail_fast=False):
		self.__console = console
		self.__service = service
		self.__last_request_time = 0.0
		# retry waits double from this, unless the server sends Retry-After
		self.__backoff_delay = 120.0
		self.min_delay = min_delay
		self.delay_jitter = delay_jitter
		self.max_requests = max_requests
		self.request_count = 0
		self.max_attempts = 3
		self.retryable_codes = {429, 500, 502, 503, 504}
		# set by --fast: the first failure raises FastPaceBroken instead of backing off
		self.fail_fast = fail_fast

	# wait out the jittered delay since the last request, stop once the run budget is spent
	def wait_turn(self):
		if self.request_count >= self.max_requests:
			raise RequestBudgetExhausted('%s: %d requests this run' % (self.__service, self.max_requests))
		seconds = self.__last_request_time + self.min_delay + random.uniform(0, self.delay_jitter) - time.time()
		if self.__last_request_time and seconds > 0:
			self.__console.wait(seconds, 'before the next %s request' % self.__service)
		self.request_count += 1
		self.__last_request_time = time.time()

	# sleep after a failed request: Retry-After when given, else a doubling backoff
	def back_off(self, attempt, retry_after=None):
		seconds = self.__backoff_delay * 2 ** attempt
		if retry_after and retry_after.isdigit():
			seconds = max(seconds, float(retry_after))
		self.__console.wait(seconds + random.uniform(0, self.delay_jitter), '%s backing off' % self.__service)
		self.__last_request_time = time.time()

class RunProgress():

	# initialize settings
	def __init__(self, console, zmai_pacer, total_pairs, requests_per_pair):
		self.__console = console
		self.__zmai_pacer = zmai_pacer
		self.__total_pairs = total_pairs
		self.__requests_per_pair = requests_per_pair
		self.__finished_pairs = 0
		self.__start_time = time.time()
		self.__pairs_start_time = None
		# guessed ZmAI answer time until real pairs are measured
		self.__assumed_answer_seconds = 20.0

	# describe the pair about to start, with the elapsed and remaining time
	def describe_next_pair(self, stop, personality):
		if self.__pairs_start_time is None:
			self.__pairs_start_time = time.time()

		return '%s · elapsed %s · about %s left' % (self.label_pair(stop, personality),
			self.__console.format_duration(self.get_elapsed()), self.__console.format_duration(self.__estimate_seconds_left()))

	# label the current pair with its place in the run
	def label_pair(self, stop, personality):
		return '[%d/%d] %s / %s' % (self.__finished_pairs + 1, self.__total_pairs, stop, personality)

	# count the current pair as finished
	def finish_pair(self):
		self.__finished_pairs += 1

	# get the seconds since the start of the run
	def get_elapsed(self):
		return time.time() - self.__start_time

	# estimate the time left: remaining pairs at the measured pace, capped by the ZmAI requests the run still allows
	def __estimate_seconds_left(self):
		pacer = self.__zmai_pacer
		if self.__finished_pairs and pacer.request_count:
			seconds = time.time() - self.__pairs_start_time
			seconds_per_pair = seconds / self.__finished_pairs
			seconds_per_request = seconds / pacer.request_count
		else:
			seconds_per_request = pacer.min_delay + pacer.delay_jitter / 2 + self.__assumed_answer_seconds
			seconds_per_pair = seconds_per_request * self.__requests_per_pair

		return min((self.__total_pairs - self.__finished_pairs) * seconds_per_pair,
			(pacer.max_requests - pacer.request_count) * seconds_per_request)

class ArticleTextParser(HTMLParser):

	# initialize settings
	def __init__(self):
		super().__init__()
		self.__text_tags = {'h1', 'h2', 'h3', 'p', 'li'}
		self.__skipped_tags = {'script', 'style', 'nav', 'header', 'footer', 'form'}
		self.__open_text_tag = None
		self.__skipped_depth = 0
		self.__text_parts = []
		self.title = ''
		self.paragraphs = []

	# start collecting at a text tag, unless inside a skipped one
	def handle_starttag(self, tag, attrs):
		if tag in self.__skipped_tags:
			self.__skipped_depth += 1
		elif tag in self.__text_tags and not self.__skipped_depth:
			self.__open_text_tag = tag
			self.__text_parts = []

	# keep the collected text as the title or a paragraph
	def handle_endtag(self, tag):
		if tag in self.__skipped_tags:
			self.__skipped_depth = max(self.__skipped_depth - 1, 0)
		elif tag == self.__open_text_tag:
			text = ' '.join(''.join(self.__text_parts).split())
			if tag == 'h1' and not self.title:
				self.title = text
			elif len(text) > 30:
				self.paragraphs.append(text)
			self.__open_text_tag = None

	# collect the visible text
	def handle_data(self, data):
		if self.__open_text_tag and not self.__skipped_depth:
			self.__text_parts.append(data)

class Crta():

	# initialize settings
	def __init__(self, console, pacer, cache_folder):
		self.__console = console
		self.__pacer = pacer
		self.__cache_folder = cache_folder
		self.__listing_path = cache_folder / 'listing.json'
		self.__home_url = 'https://crta.rs/'
		self.__listing_url = 'https://crta.rs/kategorija/q_a/'
		self.__max_listing_pages = 15
		self.__listing_max_age = 7 * 24 * 3600
		self.__excerpt_limit = 3500
		# names this script openly, so crta.rs can tell it apart from browsers and block it if it wants
		self.__user_agent = 'glasalica-dialogue-updater/1.0 (+https://github.com/kreativna-blokada/blokadna-glasalica)'
		self.__article_link = re.compile(r'href="https://crta\.rs/([a-z0-9\-]+)/"')
		self.__other_slugs = {'kategorija', 'tag', 'page', 'wp-content', 'wp-json', 'feed', 'author'}
		self.__block_markers = ('Attention Required! | Cloudflare', 'cf-challenge', 'challenge-platform')
		# matched against lowercase text with diacritics stripped, so slugs match too
		self.__topics = {
			'lamp': re.compile(r'\buv\b|lamp|skenir'),
			'id': re.compile(r'licn\w* kart|pasos|identitet|jmbg|potvrd\w* mup'),
			'list': re.compile(r'biracki\w* spis|izvod\w* iz|potpis'),
			'spray': re.compile(r'sprej|prsk|nevidljiv'),
			'ballot': re.compile(r'glasack\w* listi|listic'),
			'booth': re.compile(r'paravan|tajnost|fotografis|zaokruz|presavi')}

	# bring missing Q&A articles into the cache; when crta.rs blocks, the cache still serves
	def refresh(self):
		self.__cache_folder.mkdir(parents=True, exist_ok=True)
		try:
			for slug in self.__list_slugs():
				article_path = self.__cache_folder / ('%s.html' % slug)
				if article_path.exists():
					continue
				page = self.__fetch('%s%s/' % (self.__home_url, slug))
				if page:
					article_path.write_text(page, encoding='utf-8')
		except (ServiceBlocked, RequestBudgetExhausted) as reason:
			print('crta.rs skipped: %s' % reason)
			print('  pages saved from a browser into %s are used instead' % self.__cache_folder)

	# collect the Q&A paragraphs about each stop from every cached article, most relevant articles first
	def collect_excerpts(self):
		articles = []
		for path in sorted(self.__cache_folder.glob('*.html')):
			article = ArticleTextParser()
			article.feed(path.read_text(encoding='utf-8', errors='replace'))
			articles.append(article)

		return {topic: self.__build_excerpt(articles, pattern) for topic, pattern in self.__topics.items()}

	# join the matching paragraphs of the articles, up to the excerpt limit
	def __build_excerpt(self, articles, pattern):
		ranked = []
		for article in articles:
			paragraphs = [paragraph for paragraph in article.paragraphs if pattern.search(self.__to_match_text(paragraph))]
			if paragraphs:
				ranked.append((article.title, paragraphs))
		ranked.sort(key=lambda entry: -len(entry[1]))

		excerpt = ''
		for title, paragraphs in ranked:
			addition = '### %s\n%s\n\n' % (title, '\n'.join(paragraphs))
			if len(excerpt) + len(addition) > self.__excerpt_limit:
				break
			excerpt += addition

		return excerpt.strip()

	# list the article slugs of the Q&A pages that name a voting stop, cached for a week
	def __list_slugs(self):
		if self.__listing_path.exists() and time.time() - self.__listing_path.stat().st_mtime < self.__listing_max_age:
			return json.loads(self.__listing_path.read_text(encoding='utf-8'))

		# fetched with our user agent, since Cloudflare answers 403 to the Python-urllib agent robots.read() sends
		robots = urllib.robotparser.RobotFileParser()
		robots.parse((self.__fetch(self.__home_url + 'robots.txt') or '').splitlines())

		slugs = []
		for number in range(1, self.__max_listing_pages + 1):
			url = self.__listing_url if number == 1 else '%spage/%d/' % (self.__listing_url, number)
			if not robots.can_fetch(self.__user_agent, url):
				break
			page = self.__fetch(url)
			if page is None:
				break
			page_slugs = [slug for slug in dict.fromkeys(self.__article_link.findall(page))
				if slug not in self.__other_slugs and slug not in slugs]
			if not page_slugs:
				break
			slugs.extend(page_slugs)

		slugs = [slug for slug in slugs
			if any(pattern.search(self.__to_match_text(slug)) for pattern in self.__topics.values())]
		self.__listing_path.write_text(json.dumps(slugs, ensure_ascii=False, indent=2), encoding='utf-8')

		return slugs

	# fetch one page politely; a Cloudflare block or 403 stops crta.rs for this run, never retried around
	def __fetch(self, url):
		for attempt in range(self.__pacer.max_attempts):
			is_last = attempt == self.__pacer.max_attempts - 1
			self.__pacer.wait_turn()
			request = urllib.request.Request(url, headers={'User-Agent': self.__user_agent})
			try:
				with urllib.request.urlopen(request, timeout=60) as response:
					page = response.read().decode('utf-8', errors='replace')
			except urllib.error.HTTPError as error:
				if error.code == 404:
					return None
				if error.code in self.__pacer.retryable_codes and not is_last:
					self.__pacer.back_off(attempt, error.headers.get('Retry-After'))
					continue
				raise ServiceBlocked('crta.rs answered %d for %s' % (error.code, url))
			except (urllib.error.URLError, TimeoutError) as error:
				if not is_last:
					self.__pacer.back_off(attempt)
					continue
				raise ServiceBlocked('crta.rs unreachable: %s' % error)
			if any(marker in page for marker in self.__block_markers):
				raise ServiceBlocked('crta.rs answered with a Cloudflare block for %s' % url)

			return page

		return None

	# lowercase a text and strip its diacritics, for the topic patterns
	def __to_match_text(self, text):
		text = text.lower().replace('đ', 'dj').replace('-', ' ')

		return ''.join(char for char in unicodedata.normalize('NFD', text) if unicodedata.category(char) != 'Mn')

class Prompts():

	# initialize settings
	def __init__(self, dialogues_folder):
		self.__rules_path = dialogues_folder / 'ZmAI_dialogues.md'
		self.__prompts_path = dialogues_folder / 'ZmAI_prompts.md'
		# assumed input limit of one ZmAI message; longer prompts are split into parts
		self.__max_message_chars = 4000
		self.__blocks = {}
		self.__tones = {}
		self.__levels = {}
		self.__rules = ''

	# read the wording of everything sent to ZmAI: the text of the ~~~ block under each "## heading"
	def read(self):
		markdown = self.__prompts_path.read_text(encoding='utf-8')
		self.__blocks = dict(re.findall(r'(?ms)^## (.+?)\n.*?^~~~\n(.*?)\n~~~$', markdown))
		self.__tones = {heading.removeprefix('Ton: '): text for heading, text in self.__blocks.items() if heading.startswith('Ton: ')}
		self.__levels = {int(level): meaning
			for level, meaning in re.findall(r'(?m)^([+-]\d+): (.+)$', self.__blocks['Nivoi odgovora'])}
		self.__rules = self.__read_rules()

	# get the allowed answer levels and their meanings
	def get_levels(self):
		return self.__levels

	# get the personalities, in the order of their tones
	def get_personalities(self):
		return list(self.__tones)

	# build the stage 1 prompt: rules, the stop, compact samples without points, covered scenarios and Crta Q&A
	def build_dialogue_prompt(self, stop_info, personality, samples, scenarios, excerpt):
		sample_text = '\n\n'.join('### %s.json\n```json\n%s\n```' % (name,
			json.dumps(self.remove_scores(dialogue), ensure_ascii=False, separators=(',', ':'))) for name, dialogue in samples.items())

		return self.__fill('Upit za dijalog',
			prompt_rules=self.__rules,
			stop_title=stop_info['title'],
			stop_content=stop_info['content'],
			personality=personality,
			tone=self.__tones[personality],
			sample_dialogues=sample_text,
			covered_scenarios='\n'.join('- %s' % scenario for scenario in scenarios),
			crta_material=excerpt or self.__blocks['Bez materijala Crte'])

	# build the stage 2 prompt: one level per answer, judged by how grave the transgression is
	def build_rating_prompt(self, dialogue):
		return self.__fill('Upit za ocenu', answer_levels=self.__blocks['Nivoi odgovora'], dialogue=self.__outline(dialogue))

	# build the message that asks ZmAI to correct its answer
	def build_correction(self, problem):
		return self.__fill('Ispravka odgovora', answer_error=problem)

	# list the ZmAI messages of a prompt: one when it fits, else numbered parts
	def build_messages(self, prompt):
		if len(prompt) <= self.__max_message_chars:
			return [prompt]
		parts = self.__split(prompt)

		return [self.__fill('Poslednji deo upita' if number == len(parts) else 'Deo upita',
			part_index=number, part_count=len(parts), part_text=part) for number, part in enumerate(parts, 1)]

	# count the ZmAI messages a prompt takes
	def count_messages(self, prompt):
		return len(self.build_messages(prompt))

	# copy a dialogue without its answer points, for the points-free stage 1
	def remove_scores(self, dialogue):
		result = {}
		for node_id, node in dialogue.items():
			if 'choices' in node:
				node = {**node, 'choices': [{key: value for key, value in choice.items() if key != 'score'}
					for choice in node['choices']]}
			result[node_id] = node

		return result

	# fill in one block of ZmAI_prompts.md
	def __fill(self, heading, **values):
		return string.Template(self.__blocks[heading]).substitute(**values)

	# read "Deo 1" of ZmAI_dialogues.md without its structure samples, the stop samples show the structure
	def __read_rules(self):
		markdown = self.__rules_path.read_text(encoding='utf-8')
		start = markdown.index('# Deo 1: Pravila za prompt')
		rules = markdown[start:markdown.index('# Deo 2: Rezultat (JSON)')].strip().removesuffix('---').strip()

		return re.sub(r'(?ms)^## Struktura dijaloga \(uzorak\)\n.*?(?=^## |\Z)', '', rules).strip()

	# cut a prompt into parts that fit one message: at sections first, then paragraphs, then anywhere
	def __split(self, prompt):
		limit = self.__get_part_limit()
		pieces = []
		for section in re.split(r'(?m)^(?=#{1,3} )', prompt):
			if len(section) <= limit:
				pieces.append(section)
				continue
			for paragraph in re.split(r'(?<=\n\n)', section):
				pieces.extend(paragraph[start:start + limit] for start in range(0, len(paragraph), limit))

		parts = ['']
		for piece in pieces:
			if len(parts[-1]) + len(piece) > limit:
				parts.append('')
			parts[-1] += piece

		return [part.strip() for part in parts if part.strip()]

	# get the characters left for prompt text in one message once the part wording is added
	def __get_part_limit(self):
		return self.__max_message_chars - max(len(self.__fill(heading, part_index=99, part_count=99, part_text=''))
			for heading in ('Deo upita', 'Poslednji deo upita'))

	# write a dialogue as a plain outline, without the repeated JSON keys ZmAI's filter rejects as repetition
	def __outline(self, dialogue):
		lines = []
		for node_id, node in dialogue.items():
			lines.append('%s [%s]: %s' % (node_id, node['speaker'], node['text']))
			for number, choice in enumerate(node.get('choices', []), 1):
				next_text = ' → %s' % choice['next'] if choice.get('next') else ''
				lines.append('  %d. %s%s (%s)' % (number, choice['text'], next_text, choice['explanation']))
			if node.get('next'):
				lines.append('  → %s' % node['next'])

		return '\n'.join(lines)

class ZmAI():

	# initialize settings
	def __init__(self, pacer, prompts):
		self.__pacer = pacer
		self.__prompts = prompts
		self.__url = 'https://vernestra.app/api/assistant-chat/chat/stream'
		self.__assistant_id = 'c764b9e5-3ab9-40a6-a36f-ba2ab36bfcb8'
		# same headers the zmai.crta.rs page sends from a browser
		self.__headers = {
			'Content-Type': 'application/json',
			'Origin': 'https://zmai.crta.rs',
			'Referer': 'https://zmai.crta.rs/',
			'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0 Safari/537.36'}
		# ZmAI's answer to a message its filter rejects; fails the pair, not the run
		self.__refused_code = 422
		# start of a ZmAI error response, and of a refused message, shown with a failure
		self.__error_body_chars = 500
		self.__refused_head_chars = 200

	# ask for JSON in a new thread, with one correction when the answer does not parse or validate
	def ask_for_json(self, prompt, find_problem, stage):
		answer_text, thread_id = self.__ask_in_parts(prompt, stage)
		for is_corrected in (False, True):
			try:
				answer = self.__extract_json(answer_text)
				problem = find_problem(answer)
			except ValueError as error:
				answer, problem = None, 'JSON se ne može pročitati (%s)' % error
			if not problem:
				return answer

			# a plain text answer is ZmAI declining the topic, which a correction in the same thread does not change
			if is_corrected or '{' not in answer_text:
				break
			answer_text, thread_id = self.__ask_politely(self.__prompts.build_correction(problem), thread_id, '%s correction' % stage)

		raise UnusableAnswer('%s: %s' % (stage, problem), answer_text)

	# send a prompt, in numbered parts when it is too long, and return the answer to the last message
	def __ask_in_parts(self, prompt, stage):
		messages, answer_text, thread_id = self.__prompts.build_messages(prompt), '', None
		for number, message in enumerate(messages, 1):
			label = stage if len(messages) == 1 else '%s part %d/%d' % (stage, number, len(messages))
			answer_text, thread_id = self.__ask_politely(message, thread_id, label)

		return answer_text, thread_id

	# ask with pacing and backoff; 403 or repeated failures stop the run, a filtered message fails only its pair
	def __ask_politely(self, message, thread_id, label):
		for attempt in range(self.__pacer.max_attempts):
			is_last = attempt == self.__pacer.max_attempts - 1
			self.__pacer.wait_turn()
			try:
				return self.__ask(message, thread_id)
			except urllib.error.HTTPError as error:
				body = error.read().decode('utf-8', errors='replace')[:self.__error_body_chars]
				if error.code == self.__refused_code:
					raise RefusedMessage('ZmAI refused %s with %d: %s\n  refused message began with: %s' % (
						label, error.code, body, message[:self.__refused_head_chars]))

				# a refused request is refused again at any pace, so it never restarts the run
				if error.code not in self.__pacer.retryable_codes:
					raise ServiceBlocked('ZmAI refused the request with %d: %s' % (error.code, body))
				if self.__pacer.fail_fast:
					raise FastPaceBroken('ZmAI answered %d: %s' % (error.code, body))
				if is_last:
					raise ServiceBlocked('ZmAI answered %d: %s' % (error.code, body))
				self.__pacer.back_off(attempt, error.headers.get('Retry-After'))
			except (urllib.error.URLError, TimeoutError, RuntimeError, json.JSONDecodeError) as error:
				if self.__pacer.fail_fast:
					raise FastPaceBroken('ZmAI failed: %s' % error)
				if is_last:
					raise ServiceBlocked('ZmAI failed: %s' % error)
				self.__pacer.back_off(attempt)

		raise ServiceBlocked('ZmAI kept failing')

	# ask one message over the stream endpoint, return (answer, thread id)
	def __ask(self, message, thread_id):
		body = json.dumps({'message': message, 'assistant_id': self.__assistant_id, 'thread_id': thread_id}).encode()
		request = urllib.request.Request(self.__url, data=body, headers=self.__headers)
		answer_parts = []
		with urllib.request.urlopen(request, timeout=120) as response:
			for raw_line in response:
				line = raw_line.decode('utf-8').strip()
				if not line.startswith('data:'):
					continue
				event = json.loads(line[5:])
				if event['type'] == 'thread_id':
					thread_id = event['thread_id']
				elif event['type'] == 'delta':
					answer_parts.append(event['delta'])
				elif event['type'] == 'error':
					raise RuntimeError(event.get('error'))

		return ''.join(answer_parts), thread_id

	# read the first JSON object of an answer, fenced or not
	def __extract_json(self, answer_text):
		fenced = re.search(r'```(?:json)?\s*(\{.*?\})\s*```', answer_text, re.DOTALL)

		return json.loads(fenced.group(1) if fenced else answer_text[answer_text.find('{'):answer_text.rfind('}') + 1])

class DialogueChecker():

	# initialize settings
	def __init__(self):
		# every text of the existing dialogues ends with one of these, a cut-off ZmAI answer does not
		self.__sentence_endings = ('.', '!', '?', '…', '"', '”', '»', ')')

	# find what is wrong with a dialogue: mirrors DialogTree.find_data_error, plus speakers, loops and answer points
	def find_problem(self, dialogue, require_points):
		if not isinstance(dialogue, dict) or not isinstance(dialogue.get('root'), dict):
			return 'missing "root" node'
		for node_id, node in dialogue.items():
			problem = self.__find_node_problem(node, dialogue, require_points)
			if problem:
				return 'node "%s" %s' % (node_id, problem)
		problem = self.__find_path_problem(dialogue)
		if problem:
			return problem
		if require_points and not any(choice['score'] < 0 for node in dialogue.values() for choice in node.get('choices', [])):
			return 'no answer has negative points'

		return ''

	# find why the levels do not cover every answer with an allowed level
	def find_levels_problem(self, dialogue, levels, allowed_levels):
		if not isinstance(levels, dict):
			return 'očekuje se JSON objekat'
		asking = {node_id: node for node_id, node in dialogue.items() if 'choices' in node}
		for node_id, node in asking.items():
			node_levels = levels.get(node_id)
			if not isinstance(node_levels, list) or len(node_levels) != len(node['choices']):
				return 'čvor "%s" treba %d nivoa' % (node_id, len(node['choices']))
			if any(level not in allowed_levels for level in node_levels):
				return 'čvor "%s" ima nivo van skale' % node_id
			if not any(level > 0 for level in node_levels):
				return 'čvor "%s" nema nijedan ispravan odgovor' % node_id
		if not any(level < 0 for node_id in asking for level in levels[node_id]):
			return 'nijedan odgovor nema negativan nivo'

		return ''

	# find what is wrong with one node
	def __find_node_problem(self, node, dialogue, require_points):
		if not isinstance(node, dict) or not isinstance(node.get('text'), str):
			return 'needs a "text" string'
		if node.get('speaker') not in ('LEFT', 'RIGHT'):
			return 'needs "speaker" LEFT or RIGHT'
		if not self.__is_complete(node['text']):
			return 'text is empty or cut off'
		if node['text'].lstrip().startswith(('[ANG]', '[POL]')):
			return 'keeps an [ANG]/[POL] tag'
		if 'choices' in node:
			problem = self.__find_choices_problem(node['choices'], require_points)
			if problem:
				return problem
			next_ids = [choice.get('next', '') for choice in node['choices']]
		else:
			next_ids = [node.get('next', '')]
		for next_id in next_ids:
			if not isinstance(next_id, str) or (next_id and next_id not in dialogue):
				return 'points to unknown node "%s"' % (next_id,)

		return ''

	# find what is wrong with the choices of a node
	def __find_choices_problem(self, choices, require_points):
		if not isinstance(choices, list) or not choices:
			return 'has an empty or invalid "choices"'
		for choice in choices:
			if not isinstance(choice, dict) or not isinstance(choice.get('text'), str) or not isinstance(choice.get('explanation'), str):
				return 'has a choice without text or explanation'
			if not self.__is_complete(choice['text']) or not self.__is_complete(choice['explanation']):
				return 'has a choice text or explanation empty or cut off'
			score = choice.get('score')
			if require_points and (isinstance(score, bool) or not isinstance(score, (int, float))):
				return 'has a choice without score'
		if require_points and not any(choice['score'] > 0 for choice in choices):
			return 'has no correct answer'

		return ''

	# find a loop or a node that is never reached
	def __find_path_problem(self, dialogue):
		# answers may join on a shared node, only a node leading back to itself is a loop
		visited, paths = set(), [('root', ())]
		while paths:
			node_id, ancestors = paths.pop()
			if node_id in ancestors:
				return 'node "%s" leads back to itself' % node_id
			visited.add(node_id)
			node = dialogue[node_id]
			next_ids = [choice['next'] for choice in node.get('choices', []) if choice.get('next')]
			if node.get('next'):
				next_ids.append(node['next'])
			paths.extend((next_id, ancestors + (node_id,)) for next_id in next_ids)
		unreached = set(dialogue) - visited

		return 'nodes %s are never reached from "root"' % sorted(unreached) if unreached else ''

	# check that a text ends like a sentence
	def __is_complete(self, text):
		return text.rstrip().endswith(self.__sentence_endings)

class Scoring():

	# initialize settings
	def __init__(self, calibration_path):
		self.__calibration_path = calibration_path
		self.__calibration = {}
		# points goal of the whole dialogue pool
		self.__target_max_points = 6_500_000
		self.__target_average_points = 2_000_000
		self.__player_accuracy = 0.75

	# load the score unit and answers per run implied by the content the targets were tuned on, frozen on first run
	def calibrate(self, dialogues, best_level):
		if self.__calibration_path.exists():
			self.__calibration = json.loads(self.__calibration_path.read_text(encoding='utf-8'))
			return
		best_points, average_points = self.__measure(dialogues)
		self.__calibration = {
			'score_unit': best_points / best_level,
			'best_answer_points': best_points,
			'max_run_answers': self.__target_max_points / best_points,
			'average_run_answers': self.__target_average_points / average_points}
		self.__calibration_path.parent.mkdir(parents=True, exist_ok=True)
		self.__calibration_path.write_text(json.dumps(self.__calibration, indent=2), encoding='utf-8')

	# write the levels into a draft as points, every level worth the same in every run
	def score(self, draft):
		for node_id, levels in draft['levels'].items():
			for choice, level in zip(draft['dialogue'][node_id]['choices'], levels):
				# rounded to thousands like the existing content
				choice['score'] = int(round(level * self.__calibration['score_unit'], -3))

	# print where the points of the dialogue pool land
	def print_projection(self, dialogues):
		best_points, average_points = self.__measure(dialogues)
		print('Projected average run (%.0f%% accuracy): %s' % (self.__player_accuracy * 100,
			format(self.__calibration['average_run_answers'] * average_points, ',.0f')))
		print('Projected theoretical maximum: %s' % format(self.__calibration['max_run_answers'] * best_points, ',.0f'))

	# measure the best and the average expected points of an answer screen
	def __measure(self, dialogues):
		screens = [[choice['score'] for choice in node['choices']]
			for dialogue in dialogues.values() for node in dialogue.values() if 'choices' in node]

		return max(max(scores) for scores in screens), sum(map(self.__get_expected_points, screens)) / len(screens)

	# get the points an average player expects: right picks among positive answers, wrong among negative
	def __get_expected_points(self, scores):
		positive = [score for score in scores if score > 0]
		negative = [score for score in scores if score <= 0]
		if not negative:
			return sum(positive) / len(positive)

		return self.__player_accuracy * sum(positive) / len(positive) + (1 - self.__player_accuracy) * sum(negative) / len(negative)

class Content():

	# initialize settings
	def __init__(self, console, checker, dialogues_folder):
		self.__console = console
		self.__checker = checker
		self.__dialogues_folder = dialogues_folder
		self.__content_folder = dialogues_folder / 'content'
		self.__filename = re.compile(r'voter_(\w+?)_dialog_(angry|polite)_(\d+)\.json')

	# read every readable dialogue without its update question: {file stem: dialogue}
	def read(self, report_unreadable=False):
		dialogues = {}
		for path in self.__list_paths():
			try:
				dialogues[path.stem] = self.__remove_update_question(json.loads(path.read_text(encoding='utf-8-sig')))
			except (OSError, ValueError) as error:
				if report_unreadable:
					self.__console.print_failure('✗ Skipped unreadable %s: %s' % (path.name, error))

		return dialogues

	# start a dialogue at its first voter line, past the question that asks players of old versions to update the game
	def __remove_update_question(self, dialogue):
		if 'skip_from_version' not in dialogue.get('root', {}):
			return dialogue
		first_id = dialogue['root']['choices'][0]['next']

		return {'root': dialogue[first_id], **{node_id: node for node_id, node in dialogue.items() if node_id not in ('root', first_id)}}

	# count the dialogue files
	def count(self):
		return len(self.__list_paths())

	# add a dialogue as a new file and return its name
	def add(self, topic, personality, dialogue):
		name = 'voter_%s_dialog_%s_%02d.json' % (topic, personality, self.__get_next_index(topic, personality))
		text = json.dumps(dialogue, ensure_ascii=False, indent=2) + '\n'
		(self.__content_folder / name).write_text(text, encoding='utf-8')

		return name

	# find the dialogues untracked in git: ([(topic, personality)] of the valid ones, problems of the broken ones)
	def find_untracked(self):
		finished, problems = [], []
		for untracked_path in self.__list_untracked():
			path = self.__dialogues_folder / untracked_path
			match = self.__filename.fullmatch(path.name)
			if not match:
				continue
			try:
				problem = self.__checker.find_problem(json.loads(path.read_text(encoding='utf-8-sig')), require_points=True)
			except (OSError, ValueError) as error:
				problem = 'unreadable JSON (%s)' % error
			if problem:
				problems.append('%s: %s' % (path.name, problem))
			else:
				finished.append((match.group(1), match.group(2)))

		return finished, problems

	# list the dialogue files
	def __list_paths(self):
		return sorted(self.__content_folder.glob('voter_*.json'))

	# list the content files untracked in git, none when git fails
	def __list_untracked(self):
		try:
			return subprocess.run(['git', '-C', str(self.__dialogues_folder), 'ls-files', '--others', '--exclude-standard',
				'--', self.__content_folder.name], capture_output=True, text=True, check=True).stdout.splitlines()
		except (OSError, subprocess.CalledProcessError) as error:
			print('Earlier untracked dialogues not checked, git failed: %s' % error)

		return []

	# get the next free file index of a stop and personality
	def __get_next_index(self, topic, personality):
		matches = [self.__filename.fullmatch(path.name) for path in self.__list_paths()]
		used = [int(match.group(3)) for match in matches if match and match.group(1, 2) == (topic, personality)]

		return max(used, default=0) + 1

class Drafts():

	# initialize settings
	def __init__(self, content, checker, prompts, scoring, zmai, drafts_folder):
		self.__content = content
		self.__checker = checker
		self.__prompts = prompts
		self.__scoring = scoring
		self.__zmai = zmai
		self.__drafts_folder = drafts_folder
		# scenarios this close to an existing one count as a repeat
		self.__duplicate_ratio = 0.75
		# existing dialogues of the stop and personality sent as samples, newest first
		self.__samples_per_prompt = 1

	# make the folder that keeps the drafts between runs
	def make_folder(self):
		self.__drafts_folder.mkdir(parents=True, exist_ok=True)

	# write and rate one dialogue, saved as a draft so an interrupted run loses nothing
	def create(self, stop, stop_info, personality, dialogues, excerpt):
		topic = stop.lower()
		samples, scenarios = self.gather_context(topic, personality, dialogues)

		# a stage 1 dialogue whose rating failed is rated again instead of written anew
		path = self.__find_unrated(topic, personality)
		if path:
			dialogue = self.__read(path)['dialogue']
		else:
			prompt = self.__prompts.build_dialogue_prompt(stop_info, personality, samples, scenarios, excerpt)
			dialogue = self.__prompts.remove_scores(self.__zmai.ask_for_json(prompt,
				lambda answer: self.__checker.find_problem(answer, require_points=False), 'stage 1'))
			scenario = self.__describe_scenario(dialogue)
			if self.__is_repeated(scenario, scenarios):
				print('  skipped, repeats a covered scenario: %s' % scenario)
				return False
			path = self.__drafts_folder / ('%s_%s_%d.json' % (topic, personality, int(time.time())))
			self.__write(path, topic, personality, dialogue, None)

		# a new thread, so the rating never sits on top of the long stage 1 context
		levels = self.__zmai.ask_for_json(self.__prompts.build_rating_prompt(dialogue),
			lambda answer: self.__checker.find_levels_problem(dialogue, answer, self.__prompts.get_levels()), 'rating')
		levels = {node_id: node_levels for node_id, node_levels in levels.items() if 'choices' in dialogue.get(node_id, {})}
		self.__write(path, topic, personality, dialogue, levels)
		print('  drafted: %s' % dialogue['root']['text'])

		return True

	# score every rated draft, add it to content/ as a new file, and return the number of added files
	def publish(self):
		# drafts still waiting for their rating stay for the next run of their pair
		drafts = {path: draft for path, draft in ((path, self.__read(path)) for path in self.__list_paths())
			if draft['levels'] is not None}
		if not drafts:
			print('No new dialogues to add')
			return 0

		earlier_count = len(self.__content.read())
		for draft in drafts.values():
			self.__scoring.score(draft)
		for path, draft in drafts.items():
			problem = self.__checker.find_problem(draft['dialogue'], require_points=True)
			if problem:
				print('Dropped draft %s: %s' % (path.name, problem))
			else:
				print('Added %s' % self.__content.add(draft['topic'], draft['personality'], draft['dialogue']))
			path.unlink()
		self.__scoring.print_projection(self.__content.read())

		return self.__content.count() - earlier_count

	# find the rated drafts: ([(topic, personality)] of the valid ones, problems of the broken ones)
	def find_rated(self):
		finished, problems = [], []
		for path in self.__list_paths():
			# a draft gets its points only when published, so its dialogue and levels are checked apart
			try:
				draft = self.__read(path)
				if draft['levels'] is None:
					continue
				problem = self.__checker.find_problem(draft['dialogue'], require_points=False) \
					or self.__checker.find_levels_problem(draft['dialogue'], draft['levels'], self.__prompts.get_levels())
			except (OSError, ValueError, KeyError, TypeError) as error:
				problem = 'unreadable draft (%s)' % error
			if problem:
				problems.append('draft %s: %s' % (path.name, problem))
			else:
				finished.append((draft['topic'], draft['personality']))

		return finished, problems

	# gather the newest samples of a personality, and every scenario of the stop already in content or drafts
	def gather_context(self, topic, personality, dialogues):
		stop_dialogues = {name: dialogue for name, dialogue in dialogues.items() if 'voter_%s_dialog_' % topic in name}
		names = sorted(name for name in stop_dialogues if name.split('_')[-2] == personality)
		samples = {name: stop_dialogues[name] for name in names[-self.__samples_per_prompt:]}
		scenarios = [self.__describe_scenario(dialogue) for dialogue in stop_dialogues.values()]
		scenarios += [self.__describe_scenario(self.__read(path)['dialogue']) for path in self.__drafts_folder.glob('%s_*.json' % topic)]

		return samples, scenarios

	# list the draft files
	def __list_paths(self):
		return sorted(self.__drafts_folder.glob('*.json'))

	# find the first draft of a pair that still waits for its rating
	def __find_unrated(self, topic, personality):
		for path in sorted(self.__drafts_folder.glob('%s_%s_*.json' % (topic, personality))):
			if self.__read(path)['levels'] is None:
				return path

		return None

	# read a draft
	def __read(self, path):
		return json.loads(path.read_text(encoding='utf-8'))

	# write a draft, with no levels until it is rated
	def __write(self, path, topic, personality, dialogue, levels):
		draft = {'topic': topic, 'personality': personality, 'dialogue': dialogue, 'levels': levels}
		path.write_text(json.dumps(draft, ensure_ascii=False, indent=2), encoding='utf-8')

	# join the root text and the line it leads to, where a scenario starts to differ from the stop's generic opening
	def __describe_scenario(self, dialogue):
		root = dialogue['root']
		reply = dialogue.get(root.get('next', ''), {}).get('text', '')

		return ('%s %s' % (root['text'], reply)).strip()

	# check a scenario against the covered ones
	def __is_repeated(self, scenario, scenarios):
		return any(difflib.SequenceMatcher(None, scenario, covered).ratio() > self.__duplicate_ratio for covered in scenarios)

# running the module (the source file) as the main program
if __name__ == '__main__':
	main()
