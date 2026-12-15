---
hide:
  - navigation
  - toc
---

# Installation

The Hybrid-handler is a :simple-gnubash: **Bash script** and therefore it does not need to be installed.
After cloning the repository or downloading the source code attached to a release, you can simply run the `Hybrid-handler` script[^1].

[^1]: Be aware, that this might not work straightaway if only a very old Bash installation is available on your OS.
      However, if your Bash version is `4.x` or higher, the main script will be able to give you a complete overview of system requirements.

### The very first steps
```bash
$ git clone https://github.com/smash-transport/smash-vhlle-hybrid.git
# some standard output (1)
$ ./smash-vhlle-hybrid/Hybrid-handler
# A nice, colorful report about system requirements (2)
```

1.  Git will clone using HTTPS protocol and locally create a :file_folder: ***smash-vhlle-hybrid*** folder.
2.  :warning: At this point you will discover whether your OS is ready to go. If it is, you will see green version numbers and green ticks :white_check_mark: as in the image shown here below. If you see some red version number or red cross :x:, you need to install or update the corresponding requirement. ![Image title](../images/Helper-example.png)

### Installing codebases for the different stages

The Hybrid-handler provides an initialization script that downloads and compiles all of the codebases required for the hybrid simulation. By default, it will install all codebases in a folder :file_folder: ***codebases/*** inside the ***smash-vhlle-hybrid*** folder. Codebases that are already installed are detected and skipped; to use them, set the corresponding paths at the top of the `initialize.bash` script. When this is set up, run

```bash
$ cd smash-vhlle-hybrid
$ bash initialize.bash
```

### Setting up a configuration file

The initialization script creates an example configuration called `hybrid.yaml` in the :file_folder: ***smash-vhlle-hybrid*** folder itself, starting from the predefined `configs/predef_configs/config_TEST.yaml` and filling in the paths to the installed executables. An already existing `hybrid.yaml` is never overwritten. If you skipped the script, copy `config_TEST.yaml` to `hybrid.yaml` yourself and replace the executable paths of the stages.

### Running everything!

```bash
# From the smash-vhlle-hybrid folder, where hybrid.yaml was created
$ ./Hybrid-handler do -c hybrid.yaml --id Test_Run
# The Hybrid-handler output will be displayed here (1)
```

1.  If everything succeeds a :file_folder: ***Test_Run*** will be created and inside it a dedicated folder per stage will contain among other files the output of that stage. :tada:

## User guide table of content

<div class="grid cards" markdown>

-   :white_check_mark:{ .lg .middle } &nbsp; __Are you ready to go?__

    ---

    Software for the desired simulation stages as well as some OS utilities need to be installed.

    [:material-arrow-right-box:&nbsp; Requirements](prerequisites.md)

-   :sunrise_over_mountains:{ .lg .middle } &nbsp; __What's the main idea?__

    ---

    Everything can be done using a handy script with different execution modes.

    [:material-arrow-right-box:&nbsp; The Hybrid-handler main script](execution_modes.md)

-   :screwdriver:{ .lg .middle } &nbsp; __Wanna run?__

    ---

    Build your configuration file to use the Hybrid-handler according to your needs.

    [:material-arrow-right-box:&nbsp; The configuration file](configuration_file.md)

-   :bulb:{ .lg .middle } &nbsp; __Let's try it out!__

    ---

    If you want to make a test run or get inspired, predefined setups are available.

    [:material-arrow-right-box:&nbsp; The predefined configuration files](predefined_configs.md)

-   :material-barcode-scan:{ .lg .middle } &nbsp; __Changing parameters__

    ---

    Preparing simulations scanning over one or more parameters is straightforward.

    [:material-arrow-right-box:&nbsp; Specifying parameters scans](scans_syntax.md)

-   :clipboard:{ .lg .middle } &nbsp; __Notable changes__

    ---

    Check out the CHANGELOG to get insights on the changes between versions.

    [:material-arrow-right-box:&nbsp; The CHANGELOG](CHANGELOG/index.md)

-   :question:{ .lg .middle } &nbsp; __Questions?__

    ---

    Check out our FAQ section. If needed, feel free to open an issue in the codebase repository.

    [:material-arrow-right-box:&nbsp; Frequently asked questions](FAQ/index.md)

-   :whale:{ .lg .middle } &nbsp; __Run it in a Docker container__

    ---

    Check out our Ubuntu-based Docker image to install software and use the handler.

    [:material-arrow-right-box:&nbsp; Shipped Docker image](docker_image.md)

</div>
