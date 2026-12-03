function retrineDestination(href) {
  const match = /^https:\/\/open\.spotify\.com(?::443)?\/(?:intl-[A-Za-z]{2}(?:-[A-Za-z]{2})?\/)?(track|album|artist|playlist|show|episode)\/([A-Za-z0-9]{22})(?:[?#].*)?$/.exec(href);
  return match ? `retrine://open.spotify.com/${match[1]}/${match[2]}` : null;
}

if (typeof module !== "undefined") module.exports = retrineDestination;
