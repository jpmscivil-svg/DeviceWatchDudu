# DeviceWatch built-in knowledge (Workstream D). Reviewed, versioned data only. Nothing here comes from a user's PC.
# Learned knowledge lives separately in the user's data folder and never overrides an entry here without validation.
# A built-in entry raises nothing above "Possible" on its own. Confirmed answers still need a dedicated provider or a
# reviewed compatibility rule (DeviceWatch.ReleaseFacts).
@{
    KnowledgeVersion = '2026.11.29.1'
    Manufacturers = @(
        @{ Id = 'dell';      Name = 'Dell';       Aliases = @('Dell', 'Dell Inc.', 'Dell Technologies', 'Alienware');       Domains = @('dell.com');              Usb = @('413C'); Pci = @();       Monitor = @('DEL') }
        @{ Id = 'asus';      Name = 'ASUS';       Aliases = @('ASUS', 'ASUSTeK', 'ASUSTeK Computer Inc.', 'ROG');           Domains = @('asus.com');              Usb = @('0B05'); Pci = @('1043'); Monitor = @('AUS') }
        @{ Id = 'nvidia';    Name = 'NVIDIA';     Aliases = @('NVIDIA', 'NVIDIA Corporation');                              Domains = @('nvidia.com');            Usb = @('0955'); Pci = @('10DE'); Monitor = @() }
        @{ Id = 'samsung';   Name = 'Samsung';    Aliases = @('Samsung', 'Samsung Electronics', 'Samsung Electronics Co., Ltd.'); Domains = @('samsung.com', 'semiconductor.samsung.com'); Usb = @('04E8'); Pci = @('144D'); Monitor = @('SAM') }
        @{ Id = 'rme';       Name = 'RME';        Aliases = @('RME', 'RME Audio', 'RME GmbH', 'RME Intelligent Audio Solutions'); Domains = @('rme-audio.de');   Usb = @('2A39'); Pci = @();       Monitor = @() }
        @{ Id = 'presonus';  Name = 'PreSonus';   Aliases = @('PreSonus', 'PreSonus Audio Electronics', 'Fender');          Domains = @('presonus.com', 'fender.com'); Usb = @('194F'); Pci = @(); Monitor = @() }
        @{ Id = 'elgato';    Name = 'Elgato';     Aliases = @('Elgato', 'Elgato Systems GmbH', 'Corsair Gaming Elgato');    Domains = @('elgato.com');            Usb = @('0FD9'); Pci = @();       Monitor = @() }
        @{ Id = 'jabra';     Name = 'Jabra';      Aliases = @('Jabra', 'GN Audio A/S', 'GN Netcom A/S');                     Domains = @('jabra.com');             Usb = @('0B0E'); Pci = @();       Monitor = @() }
        @{ Id = 'm-audio';   Name = 'M-Audio';    Aliases = @('M-Audio', 'Avid M-Audio');                                    Domains = @('m-audio.com');           Usb = @('0763'); Pci = @();       Monitor = @() }
        @{ Id = 'intel';     Name = 'Intel';      Aliases = @('Intel', 'Intel Corporation', 'Intel(R) Corporation');        Domains = @('intel.com');             Usb = @('8087'); Pci = @('8086'); Monitor = @() }
        @{ Id = 'amd';       Name = 'AMD';        Aliases = @('AMD', 'Advanced Micro Devices', 'Advanced Micro Devices, Inc.'); Domains = @('amd.com');           Usb = @();       Pci = @('1002', '1022'); Monitor = @() }
        @{ Id = 'realtek';   Name = 'Realtek';    Aliases = @('Realtek', 'Realtek Semiconductor Corp.');                    Domains = @('realtek.com');           Usb = @('0BDA'); Pci = @('10EC'); Monitor = @() }
        @{ Id = 'logitech';  Name = 'Logitech';   Aliases = @('Logitech', 'Logitech Inc.', 'Logi');                          Domains = @('logitech.com', 'logi.com'); Usb = @('046D'); Pci = @();    Monitor = @() }
        @{ Id = 'microsoft'; Name = 'Microsoft';  Aliases = @('Microsoft', 'Microsoft Corporation');                        Domains = @('microsoft.com');         Usb = @('045E'); Pci = @('1414'); Monitor = @('MSF') }
        @{ Id = 'focusrite'; Name = 'Focusrite';  Aliases = @('Focusrite', 'Focusrite Audio Engineering Ltd.');             Domains = @('focusrite.com');         Usb = @('1235'); Pci = @();       Monitor = @() }
        @{ Id = 'lg';        Name = 'LG';         Aliases = @('LG', 'LG Electronics', 'LG Electronics Inc.');               Domains = @('lg.com');                Usb = @('043E'); Pci = @();       Monitor = @('GSM') }
        @{ Id = 'benq';      Name = 'BenQ';       Aliases = @('BenQ', 'BenQ Corporation');                                   Domains = @('benq.com');              Usb = @();       Pci = @();       Monitor = @('BNQ') }
        @{ Id = 'hp';        Name = 'HP';         Aliases = @('HP', 'HP Inc.', 'Hewlett-Packard');                          Domains = @('hp.com');                Usb = @('03F0'); Pci = @();       Monitor = @('HWP', 'HPN') }
        @{ Id = 'lenovo';    Name = 'Lenovo';     Aliases = @('Lenovo');                                                     Domains = @('lenovo.com');            Usb = @('17EF'); Pci = @();       Monitor = @('LEN') }
        @{ Id = 'corsair';   Name = 'Corsair';    Aliases = @('Corsair', 'Corsair Memory, Inc.', 'CORSAIR');                Domains = @('corsair.com');           Usb = @('1B1C'); Pci = @();       Monitor = @() }
        @{ Id = 'razer';     Name = 'Razer';      Aliases = @('Razer', 'Razer Inc.');                                        Domains = @('razer.com');             Usb = @('1532'); Pci = @();       Monitor = @() }
        @{ Id = 'kingston';  Name = 'Kingston';   Aliases = @('Kingston', 'Kingston Technology');                            Domains = @('kingston.com');          Usb = @('0951'); Pci = @('2646'); Monitor = @() }
        @{ Id = 'wd';        Name = 'Western Digital'; Aliases = @('Western Digital', 'WD', 'SanDisk');                     Domains = @('westerndigital.com', 'sandisk.com'); Usb = @('1058'); Pci = @('15B7'); Monitor = @() }
        @{ Id = 'native-instruments'; Name = 'Native Instruments'; Aliases = @('Native Instruments', 'Native Instruments GmbH'); Domains = @('native-instruments.com'); Usb = @('17CC'); Pci = @(); Monitor = @() }
        @{ Id = 'motu';      Name = 'MOTU';       Aliases = @('MOTU', 'Mark of the Unicorn');                                Domains = @('motu.com');              Usb = @('07FD'); Pci = @();       Monitor = @() }
        @{ Id = 'tevirtualmidi'; Name = 'teVirtualMIDI'; Aliases = @('Tobias Erichsen', 'teVirtualMIDI');                    Domains = @('tobias-erichsen.de');    Usb = @();       Pci = @();       Monitor = @() }
    )
    # Product families: how a maker's model identifiers look, and which page template serves each scope.
    ProductFamilies = @(
        @{ Maker = 'dell'; Family = 'Dell monitors'; DeviceClass = 'Monitor'; ModelPattern = '^(?:DELL\s+|Alienware\s+)?(?<model>(?:U|P|S|G|SE|E|C|AW|UP)\d{4}[A-Z]{0,4})$' }
    )
    # Official pages by template. {model} is the normalised public model; {model-lower} its lower-case form.
    SupportPages = @(
        @{ Maker = 'dell'; Family = 'Dell monitors'; Scope = 'Firmware'; Url = 'https://www.dell.com/support/home/en-us/product-support/product/dell-{model-lower}-monitor/drivers'; Kind = 'ProductDrivers' }
        @{ Maker = 'dell'; Family = 'Dell monitors'; Scope = 'Driver';   Url = 'https://www.dell.com/support/home/en-us/product-support/product/dell-{model-lower}-monitor/drivers'; Kind = 'ProductDrivers' }
    )
    # Official product lookups (step 4): the maker's own site search. Url has {model}; LinkPattern captures (?<url>...).
    # None is listed until one is verified against the maker's live site.
    ProductLookups = @()
    # Support indexes / sitemaps to search when no page is known (step 5). Defaults: https://www.<domain>/sitemap.xml.
    SupportIndexes = @(
        @{ Maker = 'rme'; Url = 'https://rme-audio.de/sitemap.xml' }
    )
    # How releases are numbered. Comparable = which part may be compared numerically, and only within the same prefix.
    VersionConventions = @(
        @{ Maker = 'dell'; Scope = 'Firmware'; Pattern = '^M\d[A-Z]\d{3}$'; Prefix = '^M\d[A-Z]'; Numeric = '\d{3}$'; Note = 'Dell monitor firmware (for example M3T105): letters name the platform; only the last three digits order releases, and only within the same prefix.' }
    )
    # Pages never used as a source, whoever proposes them.
    RejectedSources = @(
        @{ Pattern = '(?i)(driverpack|drivereasy|driverguide|drivermax|driverscape|softpedia|filehippo|uptodown|majorgeeks|techspot\.com/drivers|station-drivers|driverscloud|softonic|cnet\.com|download\.com)'; Reason = 'Third-party download site, not the maker.' }
        @{ Pattern = '(?i)(reddit\.com|forum|community|answers\.microsoft\.com|superuser\.com|tomshardware\.com/forum)'; Reason = 'Discussion pages are not release sources.' }
    )
    # Hardware revision requirements: release scope narrowed by a hardware ID fragment (none reviewed yet).
    RevisionRules = @()
}
