// The `<details>` element the event listener is attached to. `currentTarget`
// is the one field Solid's event wrapper keeps intact, and it is already the
// right node for a listener bound to that element.
export const detailsOpen = (event) => event.currentTarget.open === true;

// Close a `<details>` by id, directly on the element.
//
// Reading the disclosure's own state back is what keeps the panel and the
// signal from disagreeing. `toggle` is queued as a separate task, so right
// after the click that opened it the element is open and the signal still
// reads closed: writing `false` to it changes nothing, and the panel stays up
// through the Escape that was meant to dismiss it.
export const closeElement = (id) => () => {
  const el = document.getElementById(id);
  if (el && el.open) el.open = false;
};

// An element's own open/checked state, by id. Used where the signal is a task
// behind the DOM and the question is "is it open right now".
export const elementOpen = (id) => {
  const el = document.getElementById(id);
  return el ? el.open === true : false;
};
