// The numbered releases are history. Bare channel tags are rolling installer indexes.
const repository = 'moonrockz/mission-control';
const releases = 'https://github.com/' + repository + '/releases';
const releaseStatus = document.getElementById('release-status');
const date = new Intl.DateTimeFormat('en', {
  day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC',
});

function channelOf(release) {
  if (release.draft || !release.published_at) return;
  if (!release.prerelease && /^v\d+\.\d+\.\d+$/.test(release.tag_name)) return 'stable';
  return /^(insiders|dev)-[1-9]\d*$/.exec(release.tag_name)?.[1];
}

function checks(release) {
  const body = release.body ?? '';
  const marker = '<!-- fast-track-status:';
  const start = body.lastIndexOf(marker);
  if (start < 0) return 'Check status unavailable';
  try {
    const end = body.indexOf('-->', start);
    if (end < 0) return 'Check status unavailable';
    const json = body.slice(start + marker.length, end);
    const report = JSON.parse(json);
    if (report.format === 1 && report.channel + '-' + report.number === release.tag_name) {
      if (report.status === 'failed' || report.failed_checks?.length) return 'Checks failed';
      if (report.status === 'good' && Array.isArray(report.failed_checks) && !report.failed_checks.length &&
          Array.isArray(report.not_checked)) {
        return report.not_checked.length === 0 ? 'Checks passed' : 'Checks incomplete';
      }
    }
  } catch {
    // An incomplete report must never imply success.
  }
  return 'Check status unavailable';
}

function element(tag, text) {
  const node = document.createElement(tag);
  node.textContent = text;
  return node;
}

function releaseLink(release, timeline = false) {
  const channel = channelOf(release);
  const link = document.createElement('a');
  link.href = releases + '/tag/' + release.tag_name;
  link.className = 'release-link';
  const time = element('time', date.format(new Date(release.published_at)));
  time.dateTime = release.published_at;
  const title = element('strong', release.tag_name);
  if (timeline) {
    link.dataset.channel = channel;
    link.append(time, title, element('span', document.getElementById(channel + '-title').textContent));
  } else {
    link.append(title, time);
  }
  if (channel !== 'stable') {
    const label = checks(release);
    const note = element('small', label);
    if (label === 'Checks failed') note.className = 'failed';
    title.after(note);
  }
  if (!release.assets?.length) link.append(element('small', 'No files available'));
  return link;
}

function timelineList(entries) {
  const list = document.createElement('ol');
  for (const entry of entries) {
    const item = document.createElement('li');
    item.append(releaseLink(entry, true));
    list.append(item);
  }
  return list;
}

function showTimeline(entries) {
  const history = document.querySelector('.release-history');
  const buttons = history.querySelectorAll('button[data-filter]');
  const results = history.querySelector('.release-results');
  function select(channel) {
    for (const button of buttons) {
      button.setAttribute('aria-pressed', String(button.dataset.filter === channel));
    }
    const matching = entries.filter(entry => channel === 'all' || channelOf(entry) === channel);
    const visible = 6;
    results.replaceChildren(matching.length
      ? timelineList(matching.slice(0, visible))
      : element('p', 'No releases yet.'));
    if (matching.length > visible) {
      const more = document.createElement('details');
      more.append(element('summary', 'Earlier releases'), timelineList(matching.slice(visible)));
      results.append(more);
    }
  }
  for (const button of buttons) {
    button.addEventListener('click', () => select(button.dataset.filter));
  }
  select('all');
  history.hidden = false;
}

async function historyByChannel() {
  const entries = new Map();
  for (let page = 1; ; page++) {
    const response = await fetch('https://api.github.com/repos/' + repository + '/releases?per_page=100&page=' + page, {
      signal: AbortSignal.timeout(15000),
    });
    if (!response.ok) throw new Error('Release list unavailable');
    for (const release of await response.json()) {
      if (channelOf(release)) entries.set(release.tag_name, release);
    }
    if (!response.headers.get('Link')?.includes('rel="next"')) break;
  }
  return [...entries.values()].sort((a, b) => b.published_at.localeCompare(a.published_at));
}

releaseStatus.textContent = 'Loading releases from GitHub…';
historyByChannel().then(entries => {
  for (const section of document.querySelectorAll('.release-channels section')) {
    const latest = entries.filter(release => channelOf(release) === section.id).slice(0, 2);
    const summary = section.querySelector('.release-latest');
    if (!latest.length) summary.append(element('p', 'No releases yet.'));
    for (const release of latest) summary.append(releaseLink(release));
  }
  showTimeline(entries);
  releaseStatus.textContent = '';
}).catch(() => {
  releaseStatus.textContent = 'Could not load releases. Try again later or browse all releases on GitHub.';
});
