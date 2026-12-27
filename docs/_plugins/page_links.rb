# frozen_string_literal: true

# Gives each page the pages before and after it in the sidebar, which
# _includes/footer_custom.html links to (website.md). The theme has no such
# links. The order is the sidebar's: nav_order, each page before its children.
class PageLinks < Jekyll::Generator
  priority :lowest # after jekyll-optional-front-matter has made the pages

  def generate(site)
    pages = site.pages.select { |page| page.data['title'] && !page.data['nav_exclude'] }
    children = pages.group_by { |page| page.data['parent'] }
    ordered = in_order(children, nil)
    ordered.each_cons(2) do |page, following|
      page.data['next_page'] = link(following)
      following.data['previous_page'] = link(page)
    end
  end

  private

  def in_order(children, parent)
    children.fetch(parent, []).sort_by { |page| page.data['nav_order'] }.flat_map do |page|
      [page, *in_order(children, page.data['title'])]
    end
  end

  def link(page)
    { 'title' => page.data['title'], 'url' => page.url }
  end
end
