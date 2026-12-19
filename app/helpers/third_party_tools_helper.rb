module ThirdPartyToolsHelper
  # Descriptions starting with one of these attach directly to the link
  # ("AO MCT: check ..."); anything else is separated by a space.
  ATTACHED_PUNCTUATION = /\A[:;,.]/

  def third_party_tool_entry_content(entry)
    link = link_to(entry.name, entry.url, target: "_blank", rel: "noopener")
    description = entry.description.to_s.strip
    return link if description.empty?

    separator = description.match?(ATTACHED_PUNCTUATION) ? "" : " "
    safe_join([link, separator, description])
  end
end
