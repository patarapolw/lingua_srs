# frozen_string_literal: true

# Heading anchors as GitHub makes them (website.md), so a link to a heading
# works both there and on the site. The renderer's own rule takes a heading's
# HTML ("Links to `.md` files" gets #links-to-codemdcode-files) and drops
# letters outside a-z; GitHub's takes its text and keeps every letter.
require 'cgi'
require 'jekyll-commonmark-ghpages'

module GitHubHeadingIds
  private

  def basic_generate_id(html)
    text = CGI.unescapeHTML(html.gsub(/<[^>]*>/, ''))
    text.strip.downcase.gsub(/[^\p{Word}\- ]/, '').tr(' ', '-')
  end
end

JekyllCommonMarkCustomRenderer.prepend(GitHubHeadingIds)
