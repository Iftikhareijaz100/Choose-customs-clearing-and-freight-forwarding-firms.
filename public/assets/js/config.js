/* Gaasify website settings. Change values here, not in the other script.
   The publishable key is meant to be public: it can only call the two database
   functions submit_lead and track_events. It cannot read or change any table. */
window.GAASIFY_CONFIG = {
  supabaseUrl: 'https://kliwcigjwhxghhngdxei.supabase.co',
  supabasePublishableKey: 'sb_publishable_vQmeNQ5P4Y-UvYJpnJGpHw_PG24q1Dz',
  tracking: true, // set to false to stop counting visits (the contact form keeps working)
  smoothScroll: true // set to false for plain browser scrolling instead of the smooth glide
};
