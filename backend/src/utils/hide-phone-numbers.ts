/** Removes Indian mobile numbers, so people stay on in-app chat and no one's number is shared. */
export function hidePhoneNumbers(text: string): string {
  return text.replace(/(?<!\d)(?:\+?91[\s.-]*|0)?[6-9](?:[\s.-]*\d){9}(?!\d)/g, '[number hidden]');
}
